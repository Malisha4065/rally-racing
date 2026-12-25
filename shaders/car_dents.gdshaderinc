// Bends bodywork where the car was hit. Shared by paint, parts and glass.
const int MAX_DENTS = 8;
uniform int dent_count = 0;
uniform vec4 dent_spot[MAX_DENTS]; // Place in car space, radius.
uniform vec4 dent_push[MAX_DENTS]; // Direction times depth, strength 0-1.
instance uniform float can_dent = 0.0;

vec3 dented(vec3 place, out float crush) {
	crush = 0.0;
	if (can_dent < 0.5) {
		return place;
	}
	vec3 moved = place;
	for (int i = 0; i < dent_count; i++) {
		float reach = distance(place, dent_spot[i].xyz) / dent_spot[i].w;
		if (reach < 1.0) {
			float f = (1.0 - reach * reach) * (1.0 - reach * reach);
			vec3 fold = vec3(sin(place.y * 37.0 + place.z * 21.0), sin(place.z * 33.0 + place.x * 27.0),
					sin(place.x * 41.0 + place.y * 23.0));
			moved += dent_push[i].xyz * f + fold * 0.035 * f * dent_push[i].w;
			crush = max(crush, f * dent_push[i].w);
		}
	}
	return moved;
}

// Sharp folds instead of the smooth factory surface.
vec3 folded(vec3 normal, vec3 place, vec3 view, float crush) {
	vec3 flat_normal = normalize(cross(dFdx(place), dFdy(place)));
	flat_normal *= sign(dot(flat_normal, view));
	return normalize(mix(normal, flat_normal, smoothstep(0.03, 0.3, crush) * 0.75));
}
