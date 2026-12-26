shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Falling snow in a box that goes with the viewer. Every flake works out its
// own place, so nothing has to be sent to the graphics chip.
// INSTANCE_CUSTOM: xyz = where in the box, w = random.

uniform vec3 travelled; // How far the wind has carried the average flake.
uniform vec3 wind; // Metres per second,
uniform vec3 moving; // and the same for the viewer.
uniform float amount = 1.0; // Share of the flakes that fall.
uniform mat4 to_car; // Keeps the snow out of the cabin.
uniform vec3 car_size = vec3(0.0);
uniform vec3 box = vec3(26.0, 13.0, 26.0);

varying float strength;

void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xyz;
	float luck = INSTANCE_CUSTOM.w;
	float pace = 0.75 + 0.5 * fract(luck * 7.31);
	vec3 centre = CAMERA_POSITION_WORLD - INV_VIEW_MATRIX[2].xyz * box.x * 0.33;
	vec3 at = seed * box + travelled * pace;
	at += 0.22 * vec3(sin(TIME * 1.3 + luck * 40.0), 0.0, cos(TIME * 1.1 + luck * 57.0));
	vec3 inside = mod(at - centre + box * 0.5, box) - box * 0.5;
	at = centre + inside;
	// The shutter of the eye turns a passing flake into a streak.
	vec3 streak = (wind * pace - moving) * 0.011;
	streak *= min(1.0, 0.55 / max(length(streak), 0.001));
	vec3 near_end = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 far_end = (VIEW_MATRIX * vec4(at + streak, 1.0)).xyz;
	float away = length(near_end);
	float size = mix(0.014, 0.036, fract(luck * 3.7)) * (1.0 + away * 0.07);
	vec3 along = far_end - near_end;
	float length_ = length(along);
	vec3 way = length_ > 0.0005 ? along / length_ : vec3(0.0, 1.0, 0.0);
	vec3 side = cross(way, normalize(near_end));
	side = length(side) > 0.05 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	vec3 rise = cross(normalize(near_end), side);
	vec3 local = (to_car * vec4(at, 1.0)).xyz;
	bool in_car = all(lessThan(abs(local - vec3(0.0, car_size.y * 0.5, 0.0)), car_size * 0.5 + 0.12));
	bool shown = luck < amount && !in_car && near_end.z < -0.35;
	VERTEX = shown ? mix(near_end, far_end, UV.y) + side * (UV.x - 0.5) * size + rise * (UV.y - 0.5) * size : vec3(0.0, 0.0, 10.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	// A long streak is as bright in all as a round flake, so it is fainter.
	strength = clamp(3.2 * size / (size + length_), 0.12, 0.92);
	strength *= 1.0 - smoothstep(0.36, 0.5, max(abs(inside.x) / box.x, max(abs(inside.y) / box.y, abs(inside.z) / box.z)));
	strength *= smoothstep(0.35, 1.2, away);
}

void fragment() {
	vec2 out_ = abs(UV * 2.0 - 1.0);
	float soft = (1.0 - smoothstep(0.25, 1.0, out_.x)) * (1.0 - smoothstep(0.55, 1.0, out_.y));
	ALBEDO = vec3(0.93, 0.96, 1.0);
	ALPHA = soft * strength;
}
