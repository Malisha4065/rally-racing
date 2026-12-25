shader_type spatial;
#include "lod_blend.gdshaderinc"
// Cactus skin. UV.x counts the ribs, UV.y is metres along the stem.
// COLOR.r = occlusion, darker in the grooves.

uniform float fade_length = 0.0; // Set for small cacti, which are undergrowth.
uniform float roadside_to = 0.0;

varying float tint;

void vertex() {
	tint = INSTANCE_CUSTOM.y;
	float away = distance(MODEL_MATRIX[3].xz, viewer.xz);
	if (fade_length > 0.0) {
		float reach = mix(show_to, max(show_to, roadside_to), INSTANCE_CUSTOM.w);
		lod_range = vec2(0.0, 1.0);
		VERTEX *= 1.0 - smoothstep(reach - fade_length, reach, away);
	} else {
		lod_range = pick_lod(away, IN_SHADOW_PASS);
		VERTEX *= lod_range.y > lod_range.x ? 1.0 : 0.0;
	}
}

void fragment() {
	if (grain_hidden(FRAGCOORD.xy, lod_range)) {
		discard;
	}
	float ridge = abs(fract(UV.x) - 0.5) * 2.0;
	float blur = clamp(fwidth(UV.x) * 2.0, 0.0, 1.0);
	ridge = mix(ridge, 0.5, blur);
	vec3 color = mix(vec3(0.060, 0.090, 0.040), vec3(0.175, 0.215, 0.105), ridge);
	color = mix(color, vec3(0.21, 0.17, 0.095), tint * 0.35);
	// Bunches of pale spines along every rib.
	float dots = 1.0 - smoothstep(0.10, 0.34, abs(fract(UV.y * 22.0) - 0.5));
	float spines = smoothstep(0.80, 0.97, ridge) * dots * (1.0 - smoothstep(0.1, 0.4, blur));
	color = mix(color, vec3(0.52, 0.44, 0.30), spines * 0.8);
	ALBEDO = color * mix(0.5, 1.0, COLOR.r);
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
}
