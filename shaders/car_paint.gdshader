shader_type spatial;
#include "car_dents.gdshaderinc"
// Livery under clear lacquer, with dust and mud thrown up from the road.
// COLOR.r = baked occlusion.

uniform sampler2D livery : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mud_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 mud_color : source_color = vec3(0.56, 0.46, 0.36);
uniform float dirt = 0.0;

varying vec3 spot;
varying float crushed;

void vertex() {
	spot = VERTEX;
	float crush;
	VERTEX = dented(VERTEX, crush);
	crushed = crush;
}

void fragment() {
	vec3 paint = texture(livery, UV).rgb;
	float mud = 0.0;
	float bare = 0.0;
	if (crushed > 0.02) {
		NORMAL = folded(NORMAL, VERTEX, VIEW, crushed);
		// Paint scraped off down to primer and metal.
		float scrape = texture(mud_tex, spot.zy * vec2(0.5, 2.6) + spot.x).a * 0.6 + texture(mud_tex, spot.xy * 1.9).a * 0.4;
		bare = smoothstep(0.50, 0.62, scrape + crushed * 0.42 - 0.18);
		paint = mix(paint, vec3(0.23, 0.235, 0.24), bare);
	}
	if (dirt > 0.0) {
		vec2 p = spot.zy + vec2(spot.x * 0.6, 0.0);
		float grain = texture(mud_tex, p * 0.9).a * 0.6 + texture(mud_tex, p * 0.23).a * 0.4;
		grain = clamp((grain - 0.45) * 2.6 + 0.5, 0.0, 1.0);
		// Thickest low down and behind each wheel.
		float low = 1.0 - smoothstep(0.15, 0.95, spot.y);
		float behind = max(1.0 - abs(spot.z + 0.55) * 1.6, 1.0 - abs(spot.z - 1.85) * 2.2);
		float tail = smoothstep(1.7, 2.05, spot.z) * 0.6;
		float cover = low * 0.85 + max(behind, 0.0) * low * 0.7 + tail;
		mud = smoothstep(0.75, 1.15, cover * dirt * 1.1 + grain * 0.55);
		paint = mix(paint, mud_color, dirt * 0.16);
	}
	ALBEDO = mix(paint, mud_color * 0.85, mud);
	ROUGHNESS = mix(mix(0.32, 0.5, bare), 0.95, mud);
	METALLIC = bare * 0.6 * (1.0 - mud);
	SPECULAR = 0.5;
	CLEARCOAT = (1.0 - bare) * (1.0 - mud) * (1.0 - dirt * 0.5);
	CLEARCOAT_ROUGHNESS = 0.06;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.2;
}
