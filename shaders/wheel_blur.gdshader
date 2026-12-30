shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// What the eye sees of a fast wheel: spokes and tread smeared into rings.
// It stands still over the turning wheel and fades in with speed.
// UV.x = across the tread or out from the hub, 0 to 1. UV2.x = 1 for the tread.

uniform vec3 rim_color : source_color = vec3(0.84, 0.84, 0.82);
uniform vec3 rubber_color : source_color = vec3(0.165, 0.162, 0.158);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
instance uniform float blur = 0.0;
instance uniform float coat = 0.0;
instance uniform vec3 coat_color : source_color = vec3(0.5);

void vertex() {
	if (blur < 0.01) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float rings = texture(noise_tex, vec2(UV.x * 0.32 + 0.13, 0.4)).r;
	float is_tread = UV2.x;
	// Half of what goes past is the gap between spokes, or the groove between blocks.
	vec3 spokes = rim_color * mix(0.30, 0.62, smoothstep(0.3, 0.7, rings + (UV.x - 0.5) * 0.35));
	vec3 tread = rubber_color * mix(0.45, 1.05, smoothstep(0.35, 0.62, rings));
	vec3 base = mix(spokes, tread, is_tread);
	ALBEDO = mix(base, coat_color * (0.55 + 0.4 * rings), coat * mix(0.35, 0.62, is_tread));
	ROUGHNESS = mix(0.5, 0.95, max(is_tread, coat));
	METALLIC = 0.0;
	SPECULAR = 0.3;
	float ends = is_tread > 0.5 ? smoothstep(0.0, 0.10, UV.x) * smoothstep(1.0, 0.90, UV.x) : smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.96, UV.x);
	ALPHA = blur * ends * mix(0.82, 0.70, is_tread);
}
