#!/usr/bin/env bash
# Packs Poly Haven maps into two textures per material:
#   <name>_albedo.webp   colour + height in alpha
#   <name>_surface.webp  normal X, normal Y, roughness, ambient occlusion
# Usage: tools/pack_textures.sh <folder of downloads> <asset id>=<name> ...
src="$1"; shift
out="$(dirname "$0")/../assets/textures"
pack() {
	id="${1%%=*}"; name="${1#*=}"
	ffmpeg -v error -y -i "$src/${id}__diffuse.jpg" -i "$src/${id}__displacement.jpg" -filter_complex \
		"[0]setsar=1,format=gbrp,extractplanes=r+g+b[r][g][b];[1]setsar=1,format=gray[h];[g][b][r][h]mergeplanes=0x00102030:gbrap,format=bgra" \
		-c:v libwebp -quality 88 -compression_level 4 "$out/${name}_albedo.webp"
	ffmpeg -v error -y -i "$src/${id}__nor_gl.jpg" -i "$src/${id}__arm.jpg" -filter_complex \
		"[0]setsar=1,format=gbrp,extractplanes=r+g[nx][ny];[1]setsar=1,format=gbrp,extractplanes=r+g[ao][rough];[ny][rough][nx][ao]mergeplanes=0x00102030:gbrap,format=bgra" \
		-c:v libwebp -quality 82 -compression_level 4 "$out/${name}_surface.webp"
}
export -f pack; export src out
printf '%s\n' "$@" | xargs -P 4 -I{} bash -c 'pack "$1"' _ {}
