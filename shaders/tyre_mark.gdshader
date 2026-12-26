shader_type spatial;
render_mode skip_vertex_transform, unshaded, blend_mul, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A piece of a tyre's track, multiplied with the ground under it.
// MODEL_MATRIX holds its shape: [3] = where it starts, [0] = from there to its
// end, [1] and [2] = half its width at the start and at the end.
// INSTANCE_CUSTOM: x, y = metres along the track at the start and the end,
// z = strength at the start, plus 0 to 9 for the tread, w = strength at the end.
// COLOR: tint of the ground, a = how deep the groove is.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);

varying float along;
varying float across;
varying float strength;
varying float tread;
varying float slant; // How much the sun shines from one side of the track to the other.

void vertex() {
	float far = UV.y;
	across = UV.x * 2.0 - 1.0;
	vec3 side = mix(MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz, far);
	vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * far + side * across * 1.25;
	at.y += 0.012;
	along = mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, far);
	strength = mix(fract(INSTANCE_CUSTOM.z), INSTANCE_CUSTOM.w, far);
	tread = floor(INSTANCE_CUSTOM.z) / 9.0;
	slant = dot(normalize(side + vec3(0.00001)), sun_way);
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float away = length(seen);
	strength *= 1.0 - smoothstep(55.0, 95.0, away);
	// A little nearer to the eye than the ground, more so far away.
	VERTEX = strength > 0.0 || away < 95.0 ? seen * (1.0 - 0.0025 - away * 0.00006) : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float x = across * 1.25;
	float rough = texture(noise_tex, vec2(along * 0.9, x * 0.13)).r;
	float edge = 0.92 + (rough - 0.5) * 0.35;
	float body = 1.0 - smoothstep(edge - 0.14, edge + 0.06, abs(x));

	// Rows of blocks, or streaks where the tyre slid.
	float row = along / 0.075 + abs(x) * 0.9;
	float fine = max(fwidth(row), fwidth(x) * 3.0);
	float blocks = smoothstep(0.30, 0.42, abs(fract(row) - 0.5) + 0.12 * step(0.5, fract(x * 1.6 + floor(row) * 0.5)));
	blocks = mix(blocks, 0.5, smoothstep(0.25, 0.8, fine));
	float streaks = texture(noise_tex, vec2(along * 0.06, x * 0.55 + 0.3)).r;
	float pattern = mix(smoothstep(0.32, 0.62, streaks), blocks, tread);
	float mark = body * strength * mix(0.62, 1.0, pattern);

	// The groove: one wall in the sun, the other in shade, with a ridge outside.
	float wall = x * x * x * body - sign(x) * 0.8 * smoothstep(edge - 0.06, edge + 0.08, abs(x)) * (1.0 - smoothstep(1.02, 1.25, abs(x)));
	float light = -slant * wall * COLOR.a * strength * 0.75;

	ALBEDO = mix(vec3(1.0), COLOR.rgb, mark) * (1.0 + light);
}
