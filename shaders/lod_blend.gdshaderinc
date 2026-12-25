// Blends between levels of detail: over a stretch of road one version of a
// tree dissolves grain by grain while the next fills exactly the same grains.
uniform vec3 viewer;
uniform float show_from = 0.0;
uniform float show_to = 100000.0;
uniform float blend_from = 1.0; // Metres before show_from where it starts to appear.
uniform float blend_to = 1.0; // Metres before show_to where it starts to go.

varying flat vec2 lod_range; // Grains to draw: from x up to y.

// Grains to draw at a distance; nothing is visible unless y > x.
vec2 pick_lod(float away, bool in_shadow) {
	float appeared = show_from <= 0.0 || in_shadow ? 1.0 : clamp((away - show_from + blend_from) / blend_from, 0.0, 1.0);
	float gone = clamp((away - show_to + blend_to) / blend_to, 0.0, 1.0);
	return vec2(gone, appeared);
}

bool grain_hidden(vec2 pixel, vec2 range) {
	float grain = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return grain < range.x || grain >= range.y;
}
