shader_type sky;
// Clear sky with thin high clouds, over the desert and the mountain pass.
// Nothing in it moves, so it is only worked out once.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.20, 0.38, 0.66);
uniform vec3 middle : source_color = vec3(0.50, 0.66, 0.84);
uniform vec3 horizon : source_color = vec3(0.89, 0.80, 0.70);
uniform vec3 ground : source_color = vec3(0.66, 0.50, 0.36);
uniform float brightness = 1.25;
uniform vec3 glow = vec3(1.0, 0.80, 0.55);  // Dust or ice in the air, lit by the sun.
uniform vec3 cloud = vec3(1.0, 0.97, 0.93);
uniform float cloudiness = 0.0;

void sky() {
	float up = EYEDIR.y;
	vec3 color = mix(horizon, middle, smoothstep(0.0, 0.22, up));
	color = mix(color, zenith, smoothstep(0.12, 0.85, up));
	float to_sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	// The air glows around the sun.
	color += glow * (0.16 * pow(to_sun, 6.0) + 0.35 * pow(to_sun, 60.0));
	if (up > 0.02) {
		// Ice clouds, drawn out by the wind and seen from below.
		vec2 p = EYEDIR.xz / (up + 0.16);
		vec2 q = vec2(p.x * 0.055 + p.y * 0.030, p.y * 0.190 - p.x * 0.075);
		q += (texture(noise_tex, p * 0.045).rg - 0.5) * 0.10;
		float veil = texture(noise_tex, q).r * 0.60 + texture(noise_tex, q * 2.9 + 0.4).r * 0.27
				+ texture(noise_tex, q * 8.3 + 0.7).r * 0.13;
		float cover = smoothstep(0.50 - cloudiness, 0.80 - cloudiness, veil) * smoothstep(0.03, 0.22, up);
		color = mix(color, cloud * (0.92 + 0.35 * pow(to_sun, 8.0)), cover * 0.72);
	}
	color = mix(color, ground, smoothstep(0.0, -0.06, up));
	color *= brightness;
	if (!AT_CUBEMAP_PASS) {
		color += LIGHT0_COLOR * 40.0 * smoothstep(0.99994, 0.99998, to_sun);
	}
	COLOR = color;
}
