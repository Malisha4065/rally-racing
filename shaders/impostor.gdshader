shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
#include "lod_blend.gdshaderinc"
// Distant trees: one picture that always turns towards the viewer.

uniform sampler2D pictures : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 match_color = vec3(0.70, 0.75, 1.22); // Makes the pictures look like the 3D trees.

uniform vec3 tint_from = vec3(0.82, 0.88, 0.85);
uniform vec3 tint_to = vec3(1.15, 1.08, 0.9);

varying flat vec3 to_viewer;
varying flat float tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 look = viewer - origin;
	look.y = 0.0;
	float away = length(look);
	look /= max(away, 0.01);
	lod_range = pick_lod(away, false);
	// Far away only some trees are drawn. Same rule as shown_share() in forest.gd.
	float share = clamp(1.0 - (away - 550.0) / 900.0, 0.4, 1.0);
	lod_range.y = min(lod_range.y, clamp((share - INSTANCE_CUSTOM.w) / 0.04, 0.0, 1.0));
	float size = lod_range.y > lod_range.x ? length(MODEL_MATRIX[1].xyz) * INSTANCE_CUSTOM.z : 0.0;
	vec3 right = vec3(look.z, 0.0, -look.x);
	VERTEX = origin + (right * (UV.x - 0.5) * 0.5 + vec3(0.0, 1.0 - UV.y, 0.0)) * size;
	to_viewer = look;
	NORMAL = look;
	tint = INSTANCE_CUSTOM.y;
	UV2 = vec2(UV.x, 1.0 - UV.y);
	UV = vec2((INSTANCE_CUSTOM.x + 0.004 + UV.x * 0.992) * 0.25, UV.y);
}

void fragment() {
	if (grain_hidden(FRAGCOORD.xy, lod_range)) {
		discard;
	}
	vec4 texel = texture(pictures, UV);
	float level = textureQueryLod(pictures, UV).x;
	ALPHA = texel.a * (1.0 + max(level, 0.0) * 0.15);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	vec3 color = texel.rgb * match_color * mix(tint_from, tint_to, tint);
	ALBEDO = color;
	BACKLIGHT = color * 0.35;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	AO = 0.45 + 0.55 * UV2.y;
	AO_LIGHT_AFFECT = 0.4;
	// Shade the flat picture as if it were a rounded crown.
	vec3 right = vec3(to_viewer.z, 0.0, -to_viewer.x);
	vec3 round_normal = normalize(right * (UV2.x - 0.5) * 2.6 + to_viewer * 0.55 + vec3(0.0, 0.55, 0.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(round_normal, 0.0)).xyz);
}
