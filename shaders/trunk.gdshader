shader_type spatial;
#include "lod_blend.gdshaderinc"
// Bark with the same per-instance level of detail as the foliage.

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float snow = 0.0; // How much lies on top and sticks to the windward side.

varying float tint;

void vertex() {
	tint = INSTANCE_CUSTOM.y;
	float away = distance(MODEL_MATRIX[3].xz, viewer.xz);
	lod_range = pick_lod(away, IN_SHADOW_PASS);
	VERTEX *= lod_range.y > lod_range.x ? 1.0 : 0.0;
}

void fragment() {
	if (grain_hidden(FRAGCOORD.xy, lod_range)) {
		discard;
	}
	vec4 bark = texture(bark_albedo, UV);
	vec4 surface = texture(bark_surface, UV);
	ALBEDO = bark.rgb * mix(0.55, 1.05, COLOR.r) * (0.85 + 0.3 * tint);
	ROUGHNESS = surface.b;
	AO = surface.a * COLOR.r;
	SPECULAR = 0.25;
	// Bark runs along the trunk, so its normal map only leans the surface.
	vec2 bump = surface.rg * 2.0 - 1.0;
	vec3 across = normalize(cross(NORMAL, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz) + vec3(0.001)));
	vec3 along = cross(across, NORMAL);
	vec3 smooth_normal = NORMAL;
	NORMAL = normalize(NORMAL + across * bump.x + along * bump.y);
	if (snow > 0.0) {
		vec3 out_ = (INV_VIEW_MATRIX * vec4(smooth_normal, 0.0)).xyz;
		float blown = dot(out_, normalize(vec3(-0.8, 0.0, 0.6)));
		float cover = smoothstep(0.35, 0.75, out_.y + bark.g * 0.6) + smoothstep(0.72, 1.0, blown + bark.g * 0.7 - 0.12) * 0.8;
		cover = clamp(cover * snow, 0.0, 1.0);
		ALBEDO = mix(ALBEDO, vec3(0.80, 0.85, 0.92), cover);
		NORMAL = normalize(mix(NORMAL, smooth_normal, cover));
		ROUGHNESS = mix(ROUGHNESS, 0.8, cover);
	}
}
