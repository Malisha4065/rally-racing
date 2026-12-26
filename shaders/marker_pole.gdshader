shader_type spatial;
// Poles along a snowed-up road: orange, with a black top and a reflector.
// COLOR.r = 1 on black paint, COLOR.g = 1 on the reflector.

varying float up;

void vertex() {
	up = VERTEX.y;
	// Poles are too thin to see far away, so they are drawn a little thicker.
	float away = distance((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz, CAMERA_POSITION_WORLD);
	VERTEX.xz *= 1.0 + smoothstep(20.0, 220.0, away) * 1.6;
}

void fragment() {
	vec3 color = mix(vec3(0.80, 0.17, 0.02), vec3(0.03), COLOR.r);
	color = mix(color, vec3(0.90), COLOR.g);
	// Snow blown on to the lower half.
	vec3 out_ = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float cover = smoothstep(0.3, 0.8, out_.x * -0.8 + out_.z * 0.6) * smoothstep(1.7, 0.2, up);
	ALBEDO = mix(color, vec3(0.80, 0.85, 0.92), cover);
	ROUGHNESS = mix(0.5, 0.8, cover);
	EMISSION = vec3(0.9) * COLOR.g * 0.12;
}
