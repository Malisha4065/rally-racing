shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
#include "car_dents.gdshaderinc"
// Tinted from outside, almost clear from the driver's seat.

// COLOR.r = distance to the edge of the pane.
uniform bool cover = false; // A clear lamp cover instead of a window.
uniform vec3 tint : source_color = vec3(0.5);
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;

varying vec3 spot;
varying float crushed;

void vertex() {
	spot = VERTEX;
	float crush;
	VERTEX = dented(VERTEX, crush);
	crushed = crush;
}

// Rays and rings spreading from each knock.
float cracks(vec3 place) {
	float crack = 0.0;
	for (int i = 0; i < dent_count; i++) {
		vec3 away = place - dent_spot[i].xyz;
		float reach = length(away);
		float spread = dent_spot[i].w * 1.7 * dent_push[i].w;
		if (reach < spread) {
			vec3 axis = normalize(dent_push[i].xyz + vec3(0.001));
			vec3 side = normalize(cross(axis, vec3(0.31, 0.9, 0.29)));
			float turn = atan(dot(away, side), dot(away, cross(axis, side))) * 2.4;
			float bend = sin(reach * 23.0 + floor(turn) * 5.0) * 0.12;
			float ray = abs(fract(turn + bend) - 0.5);
			float ring = abs(fract(reach * 7.0 + sin(floor(turn) * 7.3) * 0.4) - 0.5);
			float thin = 0.0035 / max(reach, 0.05);
			float line = max(1.0 - smoothstep(0.0, thin * 2.4 + fwidth(turn), ray),
					(1.0 - smoothstep(0.0, 0.022 + fwidth(reach) * 7.0, ring)) * 0.7);
			crack = max(crack, line * (1.0 - reach / spread));
		}
	}
	return clamp(crack * 1.6, 0.0, 1.0);
}

void fragment() {
	float edge = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = vec3(0.015, 0.02, 0.022);
	METALLIC = 0.0;
	ROUGHNESS = 0.07;
	if (cover) {
		ALBEDO = tint;
		SPECULAR = 0.6;
		ALPHA = 0.10 + 0.55 * edge;
	} else if (FRONT_FACING) {
		SPECULAR = 0.9;
		ALPHA = 0.52 + 0.4 * edge;
	} else {
		SPECULAR = 0.0;
		// Dust and smears on the screen, thicker towards the corners.
		float smear = texture(detail_tex, spot.xy * vec2(1.3, 2.1)).b;
		ALBEDO = vec3(0.30, 0.29, 0.27);
		ALPHA = 0.018 + 0.05 * smear * smear * (1.6 - COLOR.r);
	}
	// Black printed border.
	float border = cover ? 0.0 : 1.0 - smoothstep(0.14, 0.26, COLOR.r);
	ALBEDO = mix(ALBEDO, vec3(0.008), border);
	ALPHA = mix(ALPHA, 1.0, border);
	if (can_dent > 0.5 && dent_count > 0) {
		float crack = cracks(spot);
		ALBEDO = mix(ALBEDO, vec3(0.62, 0.68, 0.70), crack);
		ROUGHNESS = mix(ROUGHNESS, 0.6, crack);
		ALPHA = max(ALPHA, crack * 0.75);
	}
}
