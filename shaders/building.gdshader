shader_type spatial;
// Walls, roofs and barriers of the mountain pass. UV is in metres.
// COLOR: R = occlusion, G = 1 where the paint of this one house goes, B = random.
// INSTANCE_CUSTOM.x picks that paint, INSTANCE_CUSTOM.y how weathered it is.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float metres = 2.5; // Width of the picture on the wall.
uniform vec3 color : source_color = vec3(1.0);
uniform vec3 aged : source_color = vec3(1.0); // Tint of the most weathered ones.
uniform float roughness = 0.8;
uniform float bumps = 0.0;
uniform bool is_painted = false;
uniform float snow = 1.0; // How well snow lies on it.
uniform float glow = 0.0; // Light from inside, for windows.
uniform float shine = 0.4;

varying vec3 world_normal;
varying float paint;
varying float age;

const vec3 PAINTS[6] = {vec3(0.33, 0.045, 0.03), vec3(0.045, 0.12, 0.085), vec3(0.05, 0.10, 0.19),
		vec3(0.42, 0.27, 0.08), vec3(0.30, 0.10, 0.04), vec3(0.17, 0.20, 0.21)};

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	paint = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
}

void fragment() {
	vec2 at = vec2(UV.x, UV.y) / metres;
	vec4 texel = texture(picture, at);
	vec4 shape = bumps > 0.0 ? texture(relief, at) : vec4(0.5, 0.5, roughness, 1.0);
	vec3 tone = color;
	if (is_painted) {
		tone = COLOR.g > 0.5 ? PAINTS[int(clamp(paint, 0.0, 0.999) * 6.0)] : vec3(0.70, 0.69, 0.65);
	}
	vec3 look = texel.rgb * mix(tone, tone * aged, age);
	float rough = bumps > 0.0 ? shape.b : roughness;
	vec3 out_ = normalize(world_normal);
	float cover = smoothstep(0.55, 0.80, out_.y + (texel.a - 0.5) * 0.2) * snow;
	look = mix(look, vec3(0.83, 0.87, 0.93), cover);
	ALBEDO = look * mix(0.55, 1.0, COLOR.r);
	ROUGHNESS = mix(rough, 0.8, cover);
	SPECULAR = shine;
	AO = COLOR.r * shape.a;
	AO_LIGHT_AFFECT = 0.25;
	if (glow > 0.0) {
		// Lamps behind the panes, brighter near the middle of a room.
		float warm = smoothstep(0.25, 0.95, COLOR.r);
		EMISSION = vec3(1.0, 0.56, 0.22) * warm * glow;
		AO = 1.0;
		ALBEDO = vec3(0.03, 0.035, 0.04);
	}
	if (bumps > 0.0) {
		vec2 bump = (shape.rg * 2.0 - 1.0) * bumps * (1.0 - cover);
		vec3 rise = abs(out_.y) > 0.9 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
		vec3 across = normalize(cross(rise, out_));
		vec3 along = cross(out_, across);
		NORMAL = normalize((VIEW_MATRIX * vec4(out_ + across * bump.x + along * bump.y, 0.0)).xyz);
	}
}
