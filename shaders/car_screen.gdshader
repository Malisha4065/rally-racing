shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 rows = vec2(0.0, 1.0); // Top and height of the shown part.
uniform sampler2D picture : source_color, filter_linear_mipmap;

void fragment() {
	vec2 at = vec2(UV.x, rows.x + UV.y * rows.y);
	// The picture has no smaller versions, so average all that a pixel covers.
	vec2 across = dFdx(at) / 4.0;
	vec2 along = dFdy(at) / 4.0;
	vec3 color = vec3(0.0);
	for (int x = 0; x < 4; x++) {
		for (int y = 0; y < 4; y++) {
			color += texture(picture, at + across * (float(x) - 1.5) + along * (float(y) - 1.5)).rgb;
		}
	}
	ALBEDO = color / 16.0 * 2.2 + vec3(0.004, 0.006, 0.008);
}
