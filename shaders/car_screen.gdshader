shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 rows = vec2(0.0, 1.0); // Top and height of the shown part.
uniform sampler2D picture : source_color, filter_linear_mipmap;

void fragment() {
	ALBEDO = texture(picture, vec2(UV.x, rows.x + UV.y * rows.y)).rgb * 2.2 + vec3(0.004, 0.006, 0.008);
}
