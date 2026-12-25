shader_type spatial;
// Shared by terrain and road. COLOR.r = distance to the road centre / 32 m,
// COLOR.g = 1 on the road mesh. UV = metres across and along the road.

uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 3.1;
uniform vec3 road_light : source_color = vec3(0.50, 0.42, 0.33);
uniform vec3 road_dark : source_color = vec3(0.30, 0.245, 0.19);
uniform vec3 grass_a : source_color = vec3(0.16, 0.20, 0.07);
uniform vec3 grass_b : source_color = vec3(0.30, 0.29, 0.12);
uniform vec3 soil : source_color = vec3(0.23, 0.17, 0.11);
uniform vec3 rock : source_color = vec3(0.34, 0.33, 0.31);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 p = world_pos.xz;
	float broad = texture(noise_tex, p / 95.0).r;
	float mid = texture(noise_tex, p / 17.0).r;
	float fine = texture(grain_tex, p / 2.3).r;
	float close = texture(grain_tex, p / 0.71).r;

	float slope = 1.0 - normalize(world_normal).y;
	vec3 ground = mix(grass_a, grass_b, smoothstep(0.3, 0.7, broad * 0.6 + mid * 0.4));
	ground = mix(ground, soil, smoothstep(0.52, 0.72, mid + slope * 1.2));
	ground = mix(ground, rock, smoothstep(0.24, 0.42, slope + (fine - 0.5) * 0.15));
	ground *= 0.62 + 0.45 * fine + 0.3 * close;
	float rough = 0.95;

	float side = COLOR.r * 32.0;
	float edge = half_width + 0.35 + (mid - 0.5) * 1.5 + (fine - 0.5) * 1.1;
	float on_road = 1.0 - smoothstep(-0.35, 0.45, side - edge);
	if (on_road > 0.0) {
		// Wheels sweep the tracks clean and pile loose stones between them.
		float track = exp(-pow((side - 0.8) / 0.42, 2.0));
		float loose = smoothstep(0.3, 0.75, fine * 0.55 + mid * 0.45 - track * 0.28 + 0.12);
		vec3 gravel = mix(road_dark, road_light, loose);
		gravel *= 0.55 + 0.5 * close + 0.4 * fine;
		gravel = mix(gravel, soil, smoothstep(half_width - 1.0, half_width + 0.6, side) * 0.45);
		ground = mix(ground, gravel, on_road);
		rough = mix(rough, 0.88 - track * 0.08, on_road);
	}
	ALBEDO = ground;
	ROUGHNESS = rough;
	SPECULAR = 0.25;

	// Detail normals from the grain texture, faded out with distance.
	float fade = 1.0 - smoothstep(12.0, 55.0, length(VERTEX));
	if (fade > 0.0) {
		vec2 uv = p / 0.71;
		float e = 1.0 / 256.0;
		float dx = texture(grain_tex, uv + vec2(e, 0.0)).r - close;
		float dz = texture(grain_tex, uv + vec2(0.0, e)).r - close;
		vec3 bent = normalize(world_normal - vec3(dx, 0.0, dz) * 2.4 * fade);
		NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	}
}
