shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Veils of snow that the wind drags over the ground.
// INSTANCE_CUSTOM: x = how strongly it shows, y = random.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying float strength;
varying float luck;

void vertex() {
	strength = INSTANCE_CUSTOM.x;
	luck = INSTANCE_CUSTOM.y;
	float away = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
	strength *= smoothstep(2.5, 9.0, away) * (1.0 - smoothstep(60.0, 85.0, away));
}

void fragment() {
	float torn = texture(noise_tex, vec2(UV.x * 0.55 - TIME * 0.28 + luck * 7.0, UV.y * 0.34 + luck * 3.0)).r;
	float fine = texture(noise_tex, vec2(UV.x * 1.9 - TIME * 0.75 + luck, UV.y * 0.8 + luck * 5.0)).r;
	float veil = smoothstep(0.36, 0.72, torn * 0.65 + fine * 0.42);
	float ends = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x);
	// Thin at the top, and gone before the lower edge, so no border shows.
	float low_down = smoothstep(0.0, 0.75, UV.y) * smoothstep(1.0, 0.82, UV.y);
	// Fades where it meets something solid, or it would cut the car in two.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float room = VERTEX.z - behind.z / behind.w;
	low_down *= smoothstep(0.0, 1.6, room);
	ALBEDO = vec3(0.90, 0.93, 0.98);
	ALPHA = veil * ends * low_down * strength * 0.85;
}
