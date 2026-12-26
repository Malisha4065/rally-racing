shader_type spatial;
render_mode skip_vertex_transform, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "air_light.gdshaderinc"
// A stone, lump of snow or drop thrown up by a wheel.
// MODEL_MATRIX holds its flight, as in dust_cloud.gdshader, but [1] = size,
// nothing, life in seconds.

uniform float now;
uniform mat4 to_car; // Keeps them out of the cabin.
uniform vec3 car_size = vec3(1.8, 1.4, 4.2);

varying vec3 light;
varying float strength;

void vertex() {
	float age = now - MODEL_MATRIX[2].x;
	float life = MODEL_MATRIX[1].z;
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 thrown = MODEL_MATRIX[0].xyz;
	vec3 centre = start + thrown * age * (1.0 - 0.22 * age) + vec3(0.0, -4.9 * age * age, 0.0);
	vec3 way = thrown + vec3(0.0, -9.8 * age, 0.0);
	bool gone = life <= 0.0 || age < 0.0 || age > life || centre.y < start.y - 0.12;
	vec3 inside = abs((to_car * vec4(centre, 1.0)).xyz - vec3(0.0, car_size.y * 0.55, 0.0)) - car_size * vec3(0.5, 0.52, 0.47);
	gone = gone || max(inside.x, max(inside.y, inside.z)) < 0.0;
	vec3 near_end = (VIEW_MATRIX * vec4(centre, 1.0)).xyz;
	vec3 along = (VIEW_MATRIX * vec4(way * 0.012, 0.0)).xyz;
	float away = length(near_end);
	float size = MODEL_MATRIX[1].x * (1.0 + away * 0.03);
	float reach = length(along);
	vec3 up = reach > 0.0005 ? along / reach : vec3(0.0, 1.0, 0.0);
	vec3 side = cross(up, near_end / max(away, 0.01));
	side = length(side) > 0.05 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	vec2 corner = UV - 0.5;
	VERTEX = gone ? vec3(0.0, 0.0, 10.0) : near_end + side * corner.x * size + up * corner.y * (size + reach);
	NORMAL = vec3(0.0, 0.0, 1.0);
	light = air_light(centre, vec3(0.0, 1.0, 0.0), normalize(centre - CAMERA_POSITION_WORLD));
	strength = clamp(2.2 * size / (size + reach), 0.25, 1.0) * smoothstep(0.8, 2.6, away);
}

void fragment() {
	vec2 out_ = abs(UV * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * light;
	ALPHA = strength * (1.0 - smoothstep(0.55, 1.0, length(out_)));
}
