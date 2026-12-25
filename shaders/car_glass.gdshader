shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Tinted from outside, almost clear from the driver's seat.

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = vec3(0.015, 0.02, 0.022);
	METALLIC = 0.0;
	ROUGHNESS = 0.04;
	if (FRONT_FACING) {
		SPECULAR = 0.7;
		ALPHA = 0.52 + 0.4 * edge;
	} else {
		SPECULAR = 0.0;
		ALPHA = 0.035;
	}
}
