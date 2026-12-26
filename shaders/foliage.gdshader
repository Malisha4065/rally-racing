shader_type spatial;
render_mode cull_disabled;
#include "lod_blend.gdshaderinc"
// Leaves, needles and grass. COLOR: R = occlusion, G = wind, B = random.
// Instances outside [show_from, show_to) metres from the viewer collapse, so
// each plant picks its own level of detail.

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float fade_length = 0.0;
uniform float roadside_to = 0.0; // Undergrowth beside the road reaches this far.
uniform float wind = 0.22;
uniform float brightness = 1.0;
uniform bool is_grass = false;
uniform vec3 tint_from = vec3(0.82, 0.88, 0.85);
uniform vec3 tint_to = vec3(1.15, 1.08, 0.9);
uniform bool is_snowy = false; // Snow lies on top of each branch, not under it.
uniform vec3 young_grass : source_color = vec3(0.303, 0.374, 0.158);
uniform vec3 old_grass : source_color = vec3(0.450, 0.443, 0.259);

varying float tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float away = distance(origin.xz, viewer.xz);
	float size;
	if (fade_length > 0.0) {
		// Undergrowth: each plant has its own reach. Same rule as in forest.gd.
		float reach = mix(show_to, max(show_to, roadside_to), INSTANCE_CUSTOM.w);
		lod_range = vec2(0.0, 1.0);
		size = 1.0 - smoothstep(reach - fade_length, reach, away);
	} else {
		lod_range = pick_lod(away, IN_SHADOW_PASS);
		size = lod_range.y > lod_range.x ? 1.0 : 0.0;
	}
	VERTEX *= size;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.6 + 0.4 * sin(TIME * 0.7 + origin.x * 0.05 + origin.z * 0.03);
	vec2 sway = vec2(
		sin(TIME * 1.7 + world.x * 0.35 + world.y * 0.5),
		cos(TIME * 1.3 + world.z * 0.35 + world.y * 0.4)) * gust;
	// Instances are only turned and scaled evenly, so this undoes the matrix.
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 local_sway = (vec3(sway.x, 0.0, sway.y) * turn) / dot(turn[0], turn[0]);
	VERTEX += local_sway * COLOR.g * wind * 0.35 * size;
	tint = INSTANCE_CUSTOM.y;
}

void fragment() {
	if (grain_hidden(FRAGCOORD.xy, lod_range)) {
		discard;
	}
	vec3 color;
	if (is_grass) {
		vec3 fresh = mix(young_grass, old_grass, tint * 0.7 + COLOR.b * 0.3);
		color = fresh * mix(0.45, 1.35, UV.y);
	} else {
		vec4 texel = texture(atlas, UV);
		// Smaller mip levels lose coverage, which would thin distant trees.
		float level = textureQueryLod(atlas, UV).x;
		ALPHA = texel.a * (1.0 + max(level, 0.0) * 0.12);
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		color = texel.rgb * mix(tint_from, tint_to, tint);
		if (is_snowy) {
			vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
			face *= -sign(dot(face, VERTEX));
			float above = (INV_VIEW_MATRIX * vec4(face, 0.0)).y;
			color *= mix(vec3(0.24, 0.29, 0.32), vec3(1.0), smoothstep(-0.30, 0.22, above));
		}
	}
	color *= brightness * (0.85 + 0.3 * COLOR.b);
	ALBEDO = color * mix(0.55, 1.0, COLOR.r);
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	BACKLIGHT = color * 0.55;
	// Keep the hand-made round normals on both sides of each card.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
