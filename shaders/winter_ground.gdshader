shader_type spatial;
#include "road_smear.gdshaderinc"
// Snowy terrain and road of the mountain pass.
// COLOR.r = distance to the road centre / 32 m, COLOR.g = 1 on the road mesh,
// where COLOR.b = how far it has thawed to tarmac, COLOR.a = how icy it is, and
// UV = metres across and along the road.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D packed_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D packed_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 3.3;
uniform sampler2D far_shade : filter_linear, repeat_disable, hint_default_white;
uniform vec4 shade_area = vec4(0.0, 0.0, 1.0, 1.0);
uniform float shadow_reach = 120.0;
uniform vec4 lake = vec4(0.0, 0.0, 1.0, -1000000.0); // x, z, radius and height of its ice.
uniform float blowing = 0.0; // How hard the wind drags loose snow over the road.
uniform vec2 gallery = vec2(0.0); // Where it starts and ends along the road.

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 road_right;  // East and south parts of the way right across the road.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	road_right = UV2;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec2 p = world_pos.xz;
	float eye = length(VERTEX);
	bool is_close = eye < 90.0;
	float blur = smear_at(eye);
	float broad = texture(noise_tex, p / 260.0).r;
	float mid = texture(noise_tex, p / 37.0).r;
	float small = texture(noise_tex, p / 7.3).r;
	float side = COLOR.r * 32.0;
	vec3 up = normalize(world_normal);

	// Snow, seen at two sizes so that it never shows a pattern.
	vec4 color = smeared(snow_albedo, p / 4.7, smear / 4.7, blur);
	vec3 drifts = texture(snow_albedo, (p.yx * vec2(1.0, -1.0) + p * 0.4) / 23.0).rgb;
	color.rgb *= mix(vec3(0.93), vec3(1.05), drifts.g) * mix(0.93, 1.03, mid);
	vec4 surface = vec4(0.5, 0.5, 0.75, 1.0);
	if (is_close) {
		surface = texture(snow_surface, p / 4.7);
	}
	vec2 bump = (surface.rg * 2.0 - 1.0) * 0.75;
	// Larger drifts, which catch the low sun from further away.
	vec2 slope = vec2(0.0);
	if (eye < 260.0) {
		float reach = 1.3;
		float here = texture(noise_tex, p / vec2(19.0, 31.0)).r;
		vec2 wave = vec2(texture(noise_tex, (p + vec2(reach, 0.0)) / vec2(19.0, 31.0)).r,
				texture(noise_tex, (p + vec2(0.0, reach)) / vec2(19.0, 31.0)).r) - here;
		slope = wave * (0.15 + 0.6 * broad) * (1.0 - smoothstep(60.0, 260.0, eye));
	}
	float shine = 0.35;

	// Rock where it is too steep for snow to lie, with snow on its ledges.
	float steep = 1.0 - up.y;
	// Far away the ground is coarser, which makes it look less steep than it is.
	float distant = smoothstep(80.0, 700.0, eye);
	float shape_near = mid * 0.5 + small * 0.25 + broad * 0.5;
	float shape_far = distant > 0.0 ? texture(noise_tex, p.yx / 610.0).r * 0.75 + broad * 0.35 + mid * 0.15 : 0.0;
	float fine_shape = mix(shape_near, shape_far, distant);
	float high = smoothstep(150.0, 420.0, world_pos.y) * distant;
	float bare = smoothstep(0.15, 0.25, steep + (fine_shape - 0.625) * 0.45 + 0.045 * distant + 0.05 * high) * (1.0 - COLOR.g);
	if (bare > 0.001) {
		float turn = smoothstep(-0.16, 0.16, abs(up.x) - abs(up.z));
		vec2 q = turn > 0.5 ? vec2(world_pos.z, -world_pos.y) : vec2(world_pos.x, -world_pos.y);
		vec4 rock = texture(rock_albedo, q / 11.0);
		vec3 near_rock = texture(rock_albedo, q / 3.3 + 0.31).rgb;
		rock.rgb = mix(vec3(dot(rock.rgb, vec3(0.33))), rock.rgb, 0.12) * vec3(0.78, 0.86, 1.02);
		rock.rgb *= mix(vec3(1.0), near_rock * 2.8, 0.85 * (1.0 - smoothstep(60.0, 220.0, eye)));
		rock.rgb *= 0.65 + 0.7 * mid;
		// Snow keeps to the hollows and the ledges.
		float fine_ledge = texture(noise_tex, vec2((p.x - p.y) / 57.0 + mid * 0.2, world_pos.y / 23.0 + small * 0.25)).r;
		float wide_ledge = texture(noise_tex, vec2((p.x - p.y * 0.6) / 410.0, world_pos.y / 190.0 + broad * 0.3)).r;
		float ledge = smoothstep(0.46, 0.64, mix(fine_ledge, wide_ledge, smoothstep(60.0, 260.0, eye)) + (rock.a - 0.5) * 0.45);
		float cover = 1.0 - bare * (1.0 - ledge * mix(0.85, 0.4, distant));
		color = mix(rock, color, cover);
		vec4 rock_bump = is_close ? texture(rock_surface, q / 3.3 + 0.31) : vec4(0.5, 0.5, 0.9, 1.0);
		bump = mix((rock_bump.rg * 2.0 - 1.0), bump, cover);
		surface = mix(rock_bump, surface, cover);
		slope *= cover;
		shine = mix(0.25, shine, cover);
	}

	float powder = 1.0 - bare;
	// The frozen lake: swept clear in places, with cracks deep in the ice.
	if (abs(world_pos.y - lake.w) < 0.14 && distance(p, lake.xy) < lake.z) {
		float swept = smoothstep(0.44, 0.60, texture(noise_tex, vec2(p.x * 0.8 + p.y * 0.3, p.y * 0.35 - p.x * 0.1) / 88.0).r * 0.7 + small * 0.2 + mid * 0.12);
		swept *= smoothstep(0.14, 0.05, abs(world_pos.y - lake.w));
		float crack = pow(1.0 - abs(texture(noise_tex, p / 47.0).g * 2.0 - 1.0), 60.0) + 0.5 * pow(1.0 - abs(texture(noise_tex, p.yx / 19.0 + 0.3).r * 2.0 - 1.0), 50.0);
		vec3 glassy = mix(vec3(0.045, 0.105, 0.150), vec3(0.13, 0.25, 0.32), broad * 0.6 + mid * 0.5) + clamp(crack, 0.0, 1.0) * 0.28;
		color.rgb = mix(color.rgb, glassy, swept);
		bump *= 1.0 - swept;
		slope *= 1.0 - swept;
		surface.b = mix(surface.b, 0.13, swept);
		surface.a = mix(surface.a, 1.0, swept);
		shine = mix(shine, 0.5, swept);
		powder *= 1.0 - swept;
	}
	if (COLOR.g > 0.5) {
		// The plough turns grit and old snow into the banks.
		float out_ = side - half_width;
		float ragged = (small - 0.5) * 0.9 + (mid - 0.5) * 0.5;
		float dirty = smoothstep(2.6, 0.3, out_ + ragged) * smoothstep(0.35, 0.75, small * 0.6 + mid * 0.5 + 0.08);
		color.rgb *= mix(vec3(1.0), vec3(0.74, 0.74, 0.76), dirty);
		float lane = 1.0 - smoothstep(-0.25, 0.35, out_ + ragged * 0.55);
		if (lane > 0.001) {
			vec2 along = vec2(UV.x / 3.3 + 0.5, UV.y / 3.9);
			vec2 along_smear = vec2(dot(smear, road_right), dot(smear, vec2(road_right.y, -road_right.x)));
			vec2 further = vec2(UV.x / 5.9 + 0.27, UV.y / 14.3 + 0.4);
			vec4 packed = smeared(packed_albedo, along, along_smear / vec2(3.3, 3.9), blur);
			vec4 far_packed = texture(packed_albedo, further);
			packed.rgb *= mix(vec3(0.70), vec3(1.0), far_packed.g);
			vec4 packed_bump = is_close ? texture(packed_surface, along) : vec4(0.5, 0.5, 0.62, 1.0);
			// Two tracks, worn smooth and a little darker, that wander.
			float wander = (texture(noise_tex, vec2(UV.y / 170.0, 0.3)).r - 0.5) * 1.1;
			float offset = abs(UV.x + wander) - 0.82;
			float track = exp(-offset * offset / 0.12);
			packed.rgb *= mix(vec3(1.04), vec3(0.80, 0.845, 0.90), track * (0.55 + 0.6 * far_packed.b));
			vec4 road = packed;
			vec2 road_bump = (packed_bump.rg * 2.0 - 1.0) * mix(1.0, 0.6, track);
			float rough = packed_bump.b - track * 0.14;
			float gloss = 0.4;
			float glitter = 0.35 * (1.0 - track);

			// Melted down to wet tarmac, with slush left between the wheels.
			float thaw = COLOR.b;
			if (thaw > 0.001) {
				float slush = smoothstep(0.55, 0.80, small * 0.55 + far_packed.r * 0.5 + (1.0 - track) * 0.20
						+ smoothstep(half_width - 1.1, half_width - 0.3, side) * 0.45 - 0.30);
				float melted = smoothstep(0.15, 0.60, thaw + (mid - 0.5) * 0.7 + (small - 0.5) * 0.5) * (1.0 - slush);
				vec4 tar = smeared(tarmac_albedo, along * 1.3, along_smear * 1.3 / vec2(3.3, 3.9), blur);
				vec4 tar_bump = is_close ? texture(tarmac_surface, along * 1.3) : vec4(0.5, 0.5, 0.8, 1.0);
				float puddle = smoothstep(0.46, 0.62, texture(noise_tex, vec2(UV.x / 9.0, UV.y / 23.0)).r + track * 0.05);
				tar.rgb *= mix(0.62, 0.34, puddle);
				road.rgb = mix(road.rgb * mix(1.0, 0.72, thaw), tar.rgb, melted);
				road_bump = mix(road_bump, (tar_bump.rg * 2.0 - 1.0) * (1.0 - puddle) * 0.7, melted);
				rough = mix(rough, mix(0.34, 0.06, puddle), melted);
				gloss = mix(gloss, 0.5, melted);
				glitter *= 1.0 - melted;
			}
			// Ice: dark, blue and smooth, with blown snow on parts of it.
			float ice = smoothstep(0.30, 0.62, COLOR.a + (small - 0.5) * 0.45 + (mid - 0.5) * 0.35);
			if (ice > 0.001) {
				float dust = smoothstep(0.52, 0.74, texture(noise_tex, vec2(UV.x / 3.1, UV.y / 12.0)).r * 0.65 + small * 0.42);
				float veins = pow(1.0 - abs(texture(noise_tex, p / 4.1).r * 2.0 - 1.0), 14.0);
				vec3 glassy = mix(vec3(0.085, 0.150, 0.200), vec3(0.20, 0.31, 0.38), far_packed.g * 0.6 + mid * 0.5) + veins * 0.13;
				glassy = mix(glassy, packed.rgb * 0.92, dust * 0.72);
				road.rgb = mix(road.rgb, glassy, ice);
				road_bump *= 1.0 - ice * (1.0 - dust * 0.6) * 0.93;
				rough = mix(rough, mix(0.15, 0.5, dust), ice);
				gloss = mix(gloss, 0.45, ice);
				glitter *= 1.0 - ice;
			}
			if (blowing > 0.02) {
				// Snakes of snow that run over the road with the wind.
				vec2 q = vec2(dot(p, vec2(0.8, -0.6)), dot(p, vec2(0.6, 0.8)));
				float snake = texture(noise_tex, vec2(q.x / 34.0 - TIME * 0.21, q.y / 6.0 + small * 0.12)).r * 0.65
						+ texture(noise_tex, vec2(q.x / 13.0 - TIME * 0.62, q.y / 2.7)).r * 0.4;
				float loose = smoothstep(0.52, 0.72, snake) * blowing;
				road.rgb = mix(road.rgb, vec3(0.86, 0.89, 0.94), loose * 0.75);
				rough = mix(rough, 0.85, loose);
			}
			color = mix(color, road, lane);
			surface.b = mix(surface.b, rough, lane);
			surface.a = mix(surface.a, packed_bump.a, lane);
			// The road runs its own way, so turn its bumps along with it.
			vec2 turned = road_right * road_bump.x + vec2(-road_right.y, road_right.x) * road_bump.y;
			turned.y = -turned.y;
			bump = mix(bump, turned, lane);
			slope *= 1.0 - lane;
			shine = mix(shine, gloss, lane);
			powder = mix(powder, glitter, lane);
		}
	}

	float beyond = smoothstep(shadow_reach * 0.72, shadow_reach * 0.98, eye);
	if (beyond > 0.0) {
		float lit = texture(far_shade, (p - shade_area.xy) * shade_area.zw).r;
		color.rgb *= mix(vec3(1.0), vec3(0.40, 0.47, 0.60), beyond * (1.0 - lit));
	}
	bump *= (1.0 - smoothstep(50.0, 90.0, eye)) * (1.0 - blur * 0.75);
	vec3 bent = normalize(up + vec3(bump.x - slope.x, 0.0, -bump.y - slope.y));
	// Crystals that catch the light one by one as the eye moves.
	if (powder > 0.05 && eye < 26.0) {
		vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
		vec3 cell = floor(world_pos * 95.0);
		float spark = hash(cell + floor(look * 23.0) * 7.0);
		float flash = step(0.9972, spark) * powder * (1.0 - smoothstep(8.0, 26.0, eye));
		surface.b = mix(surface.b, 0.12, flash);
		shine = mix(shine, 1.0, flash);
		bent = normalize(bent + (vec3(hash(cell + 3.1), 0.5, hash(cell + 7.7)) - 0.5) * 1.2 * flash);
	}
	ALBEDO = color.rgb;
	ROUGHNESS = surface.b;
	AO = surface.a;
	if (COLOR.g > 0.5 && UV.y > gallery.x && UV.y < gallery.y) {
		float deep = smoothstep(0.0, 16.0, min(UV.y - gallery.x, gallery.y - UV.y));
		AO *= mix(0.8, 0.40, deep);
	}
	AO_LIGHT_AFFECT = 0.12;
	SPECULAR = shine;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
