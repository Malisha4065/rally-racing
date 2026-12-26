// Light on small things in the air, worked out per corner. Real lighting per
// pixel is slow for clouds, and leaf shadows would cut stripes through them.
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0); // From the ground to the sun.
uniform vec3 sun_light = vec3(3.0);
uniform vec3 sky_light = vec3(0.5);
uniform float open = 1.0; // Share of the sunlight that gets through trees or a roof.
uniform sampler2D far_shade : filter_linear, repeat_disable, hint_default_white;
uniform vec4 shade_area = vec4(0.0, 0.0, 1.0, 1.0);

// at, normal and look (from the eye) are in world space.
vec3 air_light(vec3 at, vec3 normal, vec3 look) {
	float lit = textureLod(far_shade, (at.xz - shade_area.xy) * shade_area.zw, 0.0).r * open;
	float facing = 0.5 + 0.5 * dot(normal, sun_way);
	// Dust and snow glow when the sun is behind them.
	float through = pow(max(dot(look, sun_way), 0.0), 5.0) * 0.22;
	return sky_light * (0.75 + 0.25 * normal.y) + sun_light * lit * (facing * 0.33 + through);
}
