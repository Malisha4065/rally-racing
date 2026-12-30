shader_type spatial;
#include "road_smear.gdshaderinc"
// Shared by terrain and road.
// COLOR.r = distance to the road centre / 32 m, COLOR.g = 1 on the road mesh.
// *_albedo: colour + height in alpha.
// *_surface: normal X, normal Y, roughness, ambient occlusion.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loose_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D loose_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D packed_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D packed_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 3.1;
uniform vec3 canopy : source_color = vec3(0.135, 0.185, 0.095);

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
	float distance_to_eye = length(VERTEX);
	float blur = smear_at(distance_to_eye);
	float broad = texture(noise_tex, p / 210.0).r;
	float mid = texture(noise_tex, p / 31.0).r;
	float small = texture(noise_tex, p / 7.3).r;
	float side = COLOR.r * 32.0;
	vec3 up = normalize(world_normal);

	// How far from the road the forest floor starts.
	float edge = half_width + 0.15 + (mid - 0.5) * 1.5 + (small - 0.5) * 1.3;
	float on_road = 1.0 - smoothstep(-0.45, 0.45, side - edge);

	vec4 color = vec4(0.0);
	vec4 surface = vec4(0.5, 0.5, 0.9, 1.0);
	if (on_road < 0.999) {
		vec4 moss = smeared(moss_albedo, p / 2.4, smear / 2.4, blur);
		vec4 litter = smeared(litter_albedo, p / 3.4 + 0.37, smear / 3.4, blur);
		litter.rgb *= vec3(0.70, 0.74, 0.74);
		moss.rgb *= vec3(0.80, 0.86, 0.72);
		float verge = 1.0 - smoothstep(4.0, 10.0, side);
		float mossy = clamp((broad - 0.5) * 1.8 + (mid - 0.5) * 1.6 + 0.45 + verge * 0.35, 0.0, 1.0);
		float k = height_mix(litter.a, moss.a, mossy);
		color = mix(litter, moss, k);
		float rocky = smoothstep(0.2, 0.36, 1.0 - up.y + (small - 0.5) * 0.12);
		vec4 rock = vec4(0.0);
		if (rocky > 0.0) {
			// Project along the steeper axis so cliffs are not smeared.
			vec2 q = abs(up.x) > abs(up.z) ? world_pos.zy : world_pos.xy;
			rock = texture(rock_albedo, q / 4.0);
			color = mix(color, rock, rocky);
		}
		if (distance_to_eye < 90.0) {
			surface = mix(texture(litter_surface, p / 3.4 + 0.37), texture(moss_surface, p / 2.4), k);
			if (rocky > 0.0) {
				vec2 q = abs(up.x) > abs(up.z) ? world_pos.zy : world_pos.xy;
				surface = mix(surface, texture(rock_surface, q / 4.0), rocky);
			}
		}
		color.rgb *= 0.72 + 0.55 * mid;
		// Trees block most of the sky away from the road.
		surface.a *= mix(1.0, 0.5, smoothstep(5.0, 13.0, side));
		// Beyond the last drawn trees, hills take on the canopy colour.
		float far = smoothstep(650.0, 1150.0, distance_to_eye) * smoothstep(9.0, 16.0, side);
		color.rgb = mix(color.rgb, canopy * (0.55 + 0.7 * mid), far);
	}
	if (on_road > 0.001) {
		vec4 loose = smeared(loose_albedo, p / 2.9, smear / 2.9, blur);
		vec4 packed = smeared(packed_albedo, p / 2.5, smear / 2.5, blur);
		packed.rgb *= vec3(0.80, 0.84, 0.90);
		loose.rgb *= vec3(1.45, 1.38, 1.30);
		// Wheels sweep two tracks clean and throw stones to the middle and edges.
		float track = exp(-pow((side - 0.85 + (small - 0.5) * 0.3) / 0.55, 2.0));
		float stones = 0.62 - track * 0.5 + (mid - 0.5) * 0.9 + smoothstep(1.7, 3.0, side) * 0.2;
		float k = height_mix(packed.a, loose.a, clamp(stones, 0.0, 1.0));
		vec4 road = mix(packed, loose, k);
		vec4 road_surface = vec4(0.5, 0.5, 0.92, 1.0);
		if (distance_to_eye < 90.0) {
			road_surface = mix(texture(packed_surface, p / 2.5), texture(loose_surface, p / 2.9), k);
		}
		// Damp patches in the hollows.
		float damp = smoothstep(0.56, 0.7, broad * 0.5 + mid * 0.5) * (1.0 - k * 0.6);
		road.rgb *= mix(1.0, 0.62, damp);
		road_surface.b = mix(road_surface.b, 0.55, damp);
		float cover = height_mix(color.a, road.a, on_road);
		cover = on_road < 0.999 ? cover : 1.0;
		color = mix(color, road, cover);
		surface = mix(surface, road_surface, cover);
	}

	ALBEDO = color.rgb;
	ROUGHNESS = surface.b;
	AO = surface.a;
	AO_LIGHT_AFFECT = 0.15;
	SPECULAR = 0.3;
	vec2 bump = (surface.rg * 2.0 - 1.0) * (1.0 - smoothstep(50.0, 90.0, distance_to_eye)) * (1.0 - blur * 0.75);
	vec3 bent = normalize(up + vec3(bump.x, 0.0, -bump.y) * 1.1);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
