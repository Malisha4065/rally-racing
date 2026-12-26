shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "air_light.gdshaderinc"
// One puff of dust, powder snow or water behind a wheel.
// MODEL_MATRIX holds its flight: [0] = speed and way it was thrown,
// [1] = size at the start, size at the end, life in seconds,
// [2] = when it started, random, [3] = where. INSTANCE_CUSTOM.xyz = wind.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float now;
uniform mat4 to_car; // Keeps the dust out of the cabin.
uniform vec3 car_size = vec3(1.8, 1.4, 4.2);

const float DRAG = 2.6;

varying vec3 beside_car;
varying vec3 light;
varying float strength;
varying float age_part;
varying float luck;
varying float soft_over;

void vertex() {
	float age = now - MODEL_MATRIX[2].x;
	float life = MODEL_MATRIX[1].z;
	luck = MODEL_MATRIX[2].y;
	age_part = life > 0.0 ? age / life : 2.0;
	VERTEX = vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	strength = 0.0;
	if (age_part < 1.0 && age >= 0.0) {
		// The air soon stops it, and then takes it along.
		float glide = (1.0 - exp(-DRAG * age)) / DRAG;
		vec3 centre = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * glide + INSTANCE_CUSTOM.xyz * (age - glide) * 0.55;
		float size = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, sqrt(age_part));
		centre.y += size * 0.22;
		vec3 middle = (VIEW_MATRIX * vec4(centre, 1.0)).xyz;
		float turn = luck * 6.28 + (luck - 0.5) * age * 1.2;
		vec2 corner = UV * 2.0 - 1.0;
		corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
		strength = COLOR.a * smoothstep(0.0, 0.06, age_part) * pow(1.0 - age_part, 1.4);
		// Never a wall of dust right before the eye, which is slow to draw too.
		strength *= smoothstep(1.0 + size * 0.5, 3.5 + size * 1.1, length(middle));
		soft_over = size * 0.35;
		if (strength > 0.012) {
			VERTEX = middle + vec3(corner * size * 0.62, 0.0);
			vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
			beside_car = (to_car * vec4(world, 1.0)).xyz;
			// Lit like a ball, mostly from above.
			vec3 ball = normalize((INV_VIEW_MATRIX * vec4(corner * 0.7, 0.45, 0.0)).xyz + vec3(0.0, 0.7, 0.0));
			light = air_light(centre, ball, normalize(centre - CAMERA_POSITION_WORLD));
		}
	}
}

void fragment() {
	vec2 out_ = UV * 2.0 - 1.0;
	float ball = 1.0 - smoothstep(0.05, 1.0, length(out_));
	float torn = texture(noise_tex, UV * 0.42 + luck * vec2(7.0, 3.0)).r * 0.65
			+ texture(noise_tex, UV * 1.25 + luck * vec2(2.0, 9.0)).r * 0.35;
	float puff = ball * smoothstep(0.26 + 0.16 * age_part, 0.74, torn + ball * 0.22);
	// Fades where it meets the ground or the car.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	puff *= smoothstep(0.0, soft_over, VERTEX.z - behind.z / behind.w);
	vec3 off = abs(beside_car - vec3(0.0, car_size.y * 0.55, 0.0)) - car_size * vec3(0.46, 0.5, 0.46);
	puff *= smoothstep(-0.05, 0.25, max(off.x, max(off.y, off.z)));
	ALBEDO = COLOR.rgb * light;
	ALPHA = clamp(puff * strength * 2.0, 0.0, 0.95);
}
