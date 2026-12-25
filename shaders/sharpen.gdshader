shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Brings back the edges that stretching the 3D picture to the window softens.
// Sharpens least where contrast is already high, so nothing gets a halo.

uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
uniform float strength : hint_range(0.0, 1.0) = 0.5;
uniform float spread = 1.0; // Window pixels per pixel of the 3D picture.

void fragment() {
	vec2 pixel = SCREEN_PIXEL_SIZE * spread;
	vec3 here = texture(picture, SCREEN_UV).rgb;
	vec3 up = texture(picture, SCREEN_UV - vec2(0.0, pixel.y)).rgb;
	vec3 down = texture(picture, SCREEN_UV + vec2(0.0, pixel.y)).rgb;
	vec3 left = texture(picture, SCREEN_UV - vec2(pixel.x, 0.0)).rgb;
	vec3 right = texture(picture, SCREEN_UV + vec2(pixel.x, 0.0)).rgb;
	vec3 low = min(here, min(min(up, down), min(left, right)));
	vec3 high = max(here, max(max(up, down), max(left, right)));
	vec3 room = sqrt(clamp(min(low, 1.0 - high) / max(high, vec3(0.001)), 0.0, 1.0));
	vec3 weight = room * mix(-0.125, -0.2, strength) * smoothstep(0.0, 0.1, strength);
	vec3 sharp = (here + (up + down + left + right) * weight) / (1.0 + 4.0 * weight);
	COLOR = vec4(clamp(sharp, low * 0.85, mix(high, vec3(1.0), 0.15)), 1.0);
}
