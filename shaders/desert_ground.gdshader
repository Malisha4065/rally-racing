shader_type spatial;
#include "road_smear.gdshaderinc"
// Desert terrain and road. Same vertex colours and textures as ground.gdshader.
// COLOR.r = distance to the road centre / 32 m, COLOR.g = 1 on the road mesh,
// COLOR.b = how much sand covers the road.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loose_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loose_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D packed_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D packed_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 3.6;
uniform sampler2D far_shade : filter_linear, repeat_disable, hint_default_white;
uniform vec4 shade_area = vec4(0.0, 0.0, 1.0, 1.0);
uniform float shadow_reach = 120.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// Blends two layers so the taller one shows through first.
float height_mix(float a, float b, float amount) {
	return smoothstep(-0.12, 0.12, (b + amount) - (a + 1.0 - amount));
}

void fragment() {
	vec2 p = world_pos.xz;
	float eye = length(VERTEX);
	bool is_close = eye < 90.0;
	float broad = texture(noise_tex, p / 260.0).r;
	float mid = texture(noise_tex, p / 37.0).r;
	float small = texture(noise_tex, p / 7.3).r;
	float side = COLOR.r * 32.0;
	float blur = smear_at(eye);
	vec3 up = normalize(world_normal);
	float edge = half_width + 0.1 + (mid - 0.5) * 1.3 + (small - 0.5) * 1.1;
	float on_road = 1.0 - smoothstep(-0.5, 0.5, side - edge);

	vec4 color = vec4(0.0);
	vec4 surface = vec4(0.5, 0.5, 0.92, 1.0);
	if (on_road < 0.999) {
		// The flat of the triangle counts too, or sand would climb in points up
		// the foot of a wall.
		vec3 face = normalize(cross(dFdx(world_pos), dFdy(world_pos)));
		float steep = max(1.0 - up.y, (1.0 - abs(face.y)) * 0.85);
		float cliff = smoothstep(0.13, 0.26, steep + (small - 0.5) * 0.10);
		if (cliff < 0.999) {
			// Stony crust, with sand drifted over it.
			vec4 stones = smeared(loose_albedo, p / 3.6, smear / 3.6, blur);
			stones.rgb *= vec3(2.25, 1.62, 1.18);
			vec4 sand = smeared(sand_albedo, p / 3.1, smear / 3.1, blur);
			sand.rgb *= vec3(0.98, 0.90, 0.80);
			float sandy = clamp((broad - 0.5) * 2.6 + (mid - 0.5) * 1.5 + 0.55, 0.0, 1.0);
			float k = height_mix(stones.a, sand.a, sandy);
			color = mix(stones, sand, k);
			if (is_close) {
				surface = mix(texture(loose_surface, p / 3.6), texture(sand_surface, p / 3.1), k);
			}
			// Iron turns whole stretches redder.
			color.rgb *= mix(vec3(1.0), vec3(1.05, 0.78, 0.62), smoothstep(0.42, 0.7, 1.0 - broad + (mid - 0.5) * 0.4));
			color.rgb *= 0.80 + 0.40 * mid;
		}
		if (cliff > 0.001) {
			// Project from both sides, and blend where a wall turns a corner.
			float turn = smoothstep(-0.16, 0.16, abs(up.x) - abs(up.z));
			vec2 qx = vec2(world_pos.z, -world_pos.y);
			vec2 qz = vec2(world_pos.x, -world_pos.y);
			vec4 rock = vec4(0.0);
			vec4 fine = vec4(0.0);
			vec4 rock_bump = vec4(0.0);
			if (turn > 0.001) {
				rock += turn * texture(rock_albedo, qx / 13.0);
				fine += turn * texture(rock_albedo, qx / 3.7 + 0.31);
				rock_bump += turn * (is_close ? texture(rock_surface, qx / 3.7 + 0.31) : vec4(0.5, 0.5, 0.9, 1.0));
			}
			if (turn < 0.999) {
				rock += (1.0 - turn) * texture(rock_albedo, qz / 13.0);
				fine += (1.0 - turn) * texture(rock_albedo, qz / 3.7 + 0.31);
				rock_bump += (1.0 - turn) * (is_close ? texture(rock_surface, qz / 3.7 + 0.31) : vec4(0.5, 0.5, 0.9, 1.0));
			}
			rock.rgb *= mix(vec3(1.0), fine.rgb * 2.6, 0.55 * (1.0 - smoothstep(60.0, 220.0, eye)));
			// Layers that run level through every wall of the stage.
			float layer = texture(noise_tex, vec2(world_pos.y / 58.0 + (broad - 0.5) * 0.10, 0.37)).r;
			rock.rgb *= mix(vec3(0.78, 0.62, 0.55), vec3(1.42, 1.38, 1.26), smoothstep(0.32, 0.68, layer));
			rock.rgb *= 0.85 + 0.3 * mid;
			color = mix(color, rock, cliff);
			if (is_close) {
				surface = mix(surface, rock_bump, cliff);
			}
		}
	}
	if (on_road > 0.001) {
		vec4 loose = smeared(loose_albedo, p / 2.9, smear / 2.9, blur);
		vec4 packed = smeared(packed_albedo, p / 2.5, smear / 2.5, blur);
		packed.rgb *= vec3(1.22, 1.06, 0.92);
		loose.rgb *= vec3(2.15, 1.66, 1.30);
		// Wheels sweep two tracks clean and throw stones to the middle and edges.
		float track = exp(-pow((side - 0.85 + (small - 0.5) * 0.3) / 0.55, 2.0));
		float stones = 0.50 - track * 0.5 + (mid - 0.5) * 0.9 + smoothstep(1.9, 3.4, side) * 0.25;
		float k = height_mix(packed.a, loose.a, clamp(stones, 0.0, 1.0));
		vec4 road = mix(packed, loose, k);
		vec4 road_surface = vec4(0.5, 0.5, 0.92, 1.0);
		if (is_close) {
			road_surface = mix(texture(packed_surface, p / 2.5), texture(loose_surface, p / 2.9), k);
		}
		road.rgb *= 0.86 + 0.28 * broad;
		float drift = smoothstep(0.15, 0.85, COLOR.b + (mid - 0.5) * 0.5) * (1.0 - track * 0.18);
		if (drift > 0.001) {
			// Driven sand: no ripples in the wheel tracks, and a little darker.
			vec4 driven = smeared(sand_albedo, p / 3.1, smear / 3.1, blur);
			driven.rgb *= mix(vec3(0.92, 0.83, 0.73), vec3(0.74, 0.62, 0.52), track);
			road = mix(road, driven, drift);
			vec4 flat_sand = vec4(0.5, 0.5, 0.92, 1.0);
			road_surface = mix(road_surface, is_close ? mix(texture(sand_surface, p / 3.1), flat_sand, 0.35 + 0.6 * track) : flat_sand, drift);
		}
		// Sand blown over the edges.
		float cover = on_road < 0.999 ? height_mix(color.a, road.a, on_road) : 1.0;
		color = mix(color, road, cover);
		surface = mix(surface, road_surface, cover);
	}

	float beyond = smoothstep(shadow_reach * 0.72, shadow_reach * 0.98, eye);
	if (beyond > 0.0) {
		float lit = texture(far_shade, (p - shade_area.xy) * shade_area.zw).r;
		color.rgb *= mix(vec3(1.0), vec3(0.27, 0.30, 0.36), beyond * (1.0 - lit));
	}
	ALBEDO = color.rgb;
	ROUGHNESS = surface.b;
	AO = surface.a;
	AO_LIGHT_AFFECT = 0.15;
	SPECULAR = 0.25;
	vec2 bump = (surface.rg * 2.0 - 1.0) * (1.0 - smoothstep(50.0, 90.0, eye)) * (1.0 - blur * 0.75);
	vec3 bent = normalize(up + vec3(bump.x, 0.0, -bump.y) * 1.1);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
