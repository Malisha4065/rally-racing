shader_type spatial;
render_mode unshaded;
uniform sampler2D picture : source_color, filter_linear_mipmap;

void fragment() {
	ALBEDO = texture(picture, UV).rgb * 2.2 + vec3(0.004, 0.006, 0.008);
}
