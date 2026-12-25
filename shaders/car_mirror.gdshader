shader_type spatial;
// The inside mirror. Works out what the reflected ray would meet: the dark
// cabin, or the world through the rear screen. Far cheaper than a second camera.

uniform vec3 sky_color : source_color = vec3(0.62, 0.72, 0.84);
uniform vec3 trees_color : source_color = vec3(0.22, 0.27, 0.16);
uniform vec3 road_color : source_color = vec3(0.52, 0.45, 0.37);
// 0 = a forest road, 1 = open desert with hills on the horizon.
uniform float open_country = 0.0;
// Set for each car: which way the glass faces, and the rear screen it shows.
uniform vec3 facing = vec3(-0.374, -0.100, 1.0);
uniform vec3 screen = vec3(1.72, 1.02, 1.30); // How far back, bottom, top.
uniform vec2 screen_half = vec2(0.60, 0.44); // Half its width at the bottom and top.
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable;

varying vec3 spot;
varying vec3 eye;

void vertex() {
	spot = VERTEX;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	// The glass is turned towards the driver so that it shows the rear screen.
	vec3 normal = normalize(facing);
	vec3 ray = reflect(normalize(spot - eye), normal);
	vec3 seen = vec3(0.012);
	float reach = (screen.x - spot.z) / max(ray.z, 0.05);
	vec3 hit = spot + ray * reach;
	float tall = screen.z - screen.y;
	float high = (hit.y - screen.y) / tall;
	float half_width = mix(screen_half.x, screen_half.y, high);
	float edge = min(min(high, 1.0 - high) * tall, half_width - abs(hit.x));
	float open = smoothstep(0.0, 0.012, edge);
	// Bars of the cage cross in front of the rear screen.
	float bar = abs(abs(hit.x) - (screen_half.x - 0.08 - high * 0.1));
	open *= smoothstep(0.018, 0.026, bar);
	float slope = ray.y / max(length(ray.xz), 0.001);
	// Trees open up into a gap of sky above the road.
	float wood = 0.004 + min(abs(ray.x) * 0.45, 0.09) + texture(detail_tex, vec2(ray.x * 1.7, 0.3)).b * 0.035;
	float road_edge = abs(ray.x) / max(-slope, 0.001);
	vec3 ground = mix(road_color, trees_color * 1.6, smoothstep(2.2, 3.0, road_edge));
	// The trees stand a few metres back from the road.
	float trunks = 0.55 + 0.9 * texture(detail_tex, vec2(ray.x * 6.0, 0.7)).b;
	ground = mix(ground, trees_color * trunks, smoothstep(4.2, 5.2, road_edge));
	vec3 world = slope > 0.0 ? mix(trees_color * trunks, sky_color, smoothstep(wood, wood + 0.008, slope)) : ground;
	float hills = 0.012 + texture(detail_tex, vec2(ray.x * 0.9, 0.55)).b * 0.030;
	vec3 plain = slope > 0.0
			? mix(trees_color * 0.75, sky_color, smoothstep(hills, hills + 0.004, slope))
			: mix(road_color, trees_color, smoothstep(2.0, 2.8, road_edge) * smoothstep(0.0, -0.02, slope));
	world = mix(world, plain, open_country);
	seen = mix(seen, world * 0.8, open);
	ALBEDO = vec3(0.0);
	EMISSION = seen;
	ROUGHNESS = 0.08;
	SPECULAR = 0.5;
}
