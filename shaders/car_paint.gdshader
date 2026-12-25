shader_type spatial;
#include "car_dents.gdshaderinc"
// Livery under clear lacquer, with dust and mud thrown up from the road.
// COLOR.r = baked occlusion.

uniform sampler2D livery : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D panels : filter_linear_mipmap_anisotropic; // White where panels part
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D mud_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 mud_color : source_color = vec3(0.56, 0.46, 0.36);
uniform float dirt = 0.0;
uniform float dirt_height = 0.95;

varying vec3 spot;
varying float crushed;

void vertex() {
	spot = VERTEX;
	float crush;
	VERTEX = dented(VERTEX, crush);
	crushed = crush;
}

void fragment() {
	vec3 paint = texture(livery, UV).rgb;
	float mud = 0.0;
	float bare = 0.0;
	float near = 1.0 - smoothstep(2.0, 9.0, length(VERTEX));
	// Gaps between panels: dark and dull.
	float gap = texture(panels, UV).r;
	paint *= 1.0 - gap * 0.85;
	vec2 skin = abs(NORMAL.y) > 0.6 ? spot.xz : spot.zy;
	vec4 fine = texture(detail_tex, skin * 1.7);
	// Metal flakes in the darker colours, swirls left by washing.
	float dark = 1.0 - smoothstep(0.05, 0.5, max(paint.r, max(paint.g, paint.b)));
	float flake = texture(detail_tex, skin * 23.0).g;
	paint *= 1.0 + dark * near * (flake - 0.5) * 0.9;
	if (crushed > 0.02) {
		NORMAL = folded(NORMAL, VERTEX, VIEW, crushed);
		// Paint scraped off down to primer and metal.
		float scrape = texture(mud_tex, spot.zy * vec2(0.5, 2.6) + spot.x).a * 0.6 + texture(mud_tex, spot.xy * 1.9).a * 0.4;
		bare = smoothstep(0.50, 0.62, scrape + crushed * 0.42 - 0.18);
		paint = mix(paint, vec3(0.23, 0.235, 0.24), bare);
	}
	if (dirt > 0.0) {
		vec2 p = spot.zy + vec2(spot.x * 0.6, 0.0);
		float grain = texture(mud_tex, p * 0.9).a * 0.6 + texture(mud_tex, p * 0.23).a * 0.4;
		grain = clamp((grain - 0.45) * 2.0 + (texture(detail_tex, p * 0.55).b - 0.5) * 2.4 + (texture(detail_tex, p * 2.7).b - 0.5) * 1.4 + 0.5, 0.0, 1.0);
		// Thickest low down and behind each wheel.
		float low = 1.0 - smoothstep(0.15, dirt_height, spot.y);
		float behind = max(1.0 - abs(spot.z + 0.55) * 1.6, 1.0 - abs(spot.z - 1.85) * 2.2);
		float tail = smoothstep(1.7, 2.05, spot.z) * 0.6;
		float cover = low * 0.85 + max(behind, 0.0) * low * 0.7 + tail;
		mud = smoothstep(0.72, 1.12, cover * dirt * 1.1 + grain * 0.62);
		paint = mix(paint, mud_color, dirt * 0.16);
	}
	ALBEDO = mix(paint, mud_color * 0.85, mud);
	ROUGHNESS = mix(mix(0.30 + (fine.b - 0.5) * 0.12, 0.5, bare), 0.95, mud);
	METALLIC = max(bare * 0.6, dark * 0.35) * (1.0 - mud);
	SPECULAR = 0.5;
	CLEARCOAT = (1.0 - bare) * (1.0 - mud) * (1.0 - dirt * 0.5) * (1.0 - gap);
	CLEARCOAT_ROUGHNESS = 0.035 + 0.10 * fine.b * fine.b + fine.a * 0.12 * near;
	AO = COLOR.r * (1.0 - gap * 0.8);
	AO_LIGHT_AFFECT = 0.2;
}
