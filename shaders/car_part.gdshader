shader_type spatial;
render_mode cull_disabled;
#include "car_dents.gdshaderinc"
// Everything on the car that is not paint or glass.
// COLOR.r = baked occlusion.

uniform vec3 color : source_color = vec3(0.5);
uniform float roughness = 0.6;
uniform float metallic = 0.0;
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_strength = 0.0;
uniform int weave = 0; // 0 plain, 1 carbon fibre, 2 suede

varying vec3 spot;
varying vec3 facing;
varying float crushed;

void vertex() {
	spot = VERTEX;
	facing = abs(NORMAL);
	float crush;
	VERTEX = dented(VERTEX, crush);
	crushed = crush;
}

void fragment() {
	vec3 base = color;
	if (crushed > 0.02) {
		NORMAL = folded(NORMAL, VERTEX, VIEW, crushed);
	}
	float rough = roughness;
	if (weave > 0) {
		vec2 p = facing.y > 0.6 ? spot.xz : (facing.x > 0.6 ? spot.zy : spot.xy);
		float detail = 1.0 - smoothstep(0.8, 2.2, length(VERTEX));
		if (weave == 1) {
			vec2 cell = floor(p * 260.0);
			float twill = step(1.5, mod(cell.x + cell.y, 4.0));
			base *= mix(1.0, 0.55 + 0.9 * twill, detail);
			rough = mix(rough, rough + 0.16 * twill, detail);
		} else {
			float fuzz = fract(sin(dot(floor(p * 1400.0), vec2(12.9898, 78.233))) * 43758.5453);
			base *= mix(1.0, 0.75 + 0.5 * fuzz, detail);
		}
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metallic;
	SPECULAR = 0.4;
	EMISSION = glow * glow_strength;
	// Light bouncing around the cabin keeps corners from going black.
	AO = mix(0.3, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.15;
}
