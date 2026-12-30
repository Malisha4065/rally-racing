shader_type spatial;
render_mode cull_disabled;
#include "car_dents.gdshaderinc"
// Everything on the car that is not paint or glass.
// COLOR.r = baked occlusion, G and B = where the second and third colour show.

uniform vec3 color : source_color = vec3(0.5);
uniform bool striped = false;
uniform vec3 second_color : source_color = vec3(0.5);
uniform vec3 third_color : source_color = vec3(0.5);
uniform float roughness = 0.6;
uniform float metallic = 0.0;
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_strength = 0.0;
uniform int kind = 0; // 0 hard, 1 carbon fibre, 2 suede, 3 leather or moulded plastic, 4 woven cloth, 5 wire mesh
uniform float scale = 12.0; // Detail tiles per metre.
uniform float grain = 0.0; // Depth of the surface pattern.
uniform float wear = 0.0; // Scratches and rubbed edges.
uniform bool mapped = false; // Lay the pattern by UV in metres, for cloth that bends.
uniform float bounce = 0.24; // Daylight scattered around inside the cabin.
uniform bool pictured = false; // Colour comes from the label sheet.
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_tex : filter_linear_mipmap, repeat_enable; // R grain, G weave, B grime, A scratches
uniform sampler2D mud_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 mud_color : source_color = vec3(0.56, 0.46, 0.36);
uniform float dirt = 0.0;
uniform float dirt_height = 0.95;
instance uniform float outside = 0.0; // 0 cabin, 1 bodywork, 2 wheels
instance uniform float coat = 0.0; // Dust, mud or snow that a wheel picked up from the road.
instance uniform vec3 coat_color : source_color = vec3(0.5);

varying vec3 spot;
varying vec3 facing;
varying float crushed;
varying vec3 axis_x;
varying vec3 axis_y;
varying vec3 axis_z;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
	axis_x = normalize(MODELVIEW_NORMAL_MATRIX[0]);
	axis_y = normalize(MODELVIEW_NORMAL_MATRIX[1]);
	axis_z = normalize(MODELVIEW_NORMAL_MATRIX[2]);
	float crush;
	VERTEX = dented(VERTEX, crush);
	crushed = crush;
}

void fragment() {
	if (!(dot(NORMAL, NORMAL) > 0.25)) {
		NORMAL = VIEW; // Sliver triangles have no direction of their own.
	}
	vec3 base = color;
	float rough = roughness;
	float metal = metallic;
	float shine = 0.4;
	vec3 light = glow * glow_strength;
	if (pictured) {
		vec3 print = texture(picture, UV).rgb;
		base = print;
		light *= print;
	}
	if (striped) {
		float soft = fwidth(COLOR.g) * 0.7 + 0.002;
		base = mix(base, second_color, smoothstep(0.5 - soft, 0.5 + soft, COLOR.g));
		soft = fwidth(COLOR.b) * 0.7 + 0.002;
		base = mix(base, third_color, smoothstep(0.5 - soft, 0.5 + soft, COLOR.b));
	}
	if (crushed > 0.02) {
		NORMAL = folded(NORMAL, VERTEX, VIEW, crushed);
	}

	// Lay the pattern on from the side that faces it most.
	vec3 turned = abs(facing);
	vec2 p = spot.xy;
	vec3 u = axis_x;
	vec3 v = axis_y;
	if (turned.y > turned.x && turned.y > turned.z) {
		p = spot.xz;
		v = axis_z;
	} else if (turned.x > turned.z) {
		p = spot.zy;
		u = axis_z;
	}
	if (mapped) {
		p = UV;
		vec3 across = dFdx(VERTEX);
		vec3 down = dFdy(VERTEX);
		vec2 step_x = dFdx(UV);
		vec2 step_y = dFdy(UV);
		u = normalize(across * step_y.y - down * step_x.y + vec3(1e-6)) * sign(step_x.x * step_y.y - step_y.x * step_x.y);
		v = normalize(cross(NORMAL, u));
	}
	vec4 broad = texture(detail_tex, p * 2.3 + 0.37);
	float near = 1.0 - smoothstep(0.7, 2.6, length(VERTEX));
	float hole = 0.0;
	if (kind == 5) {
		// Hexagons of wire over darkness; blends to an even tone far away.
		vec2 q = p * 62.0;
		vec2 grid = vec2(1.0, 1.7320508);
		vec2 a = mod(q, grid) - grid * 0.5;
		vec2 b = mod(q - grid * 0.5, grid) - grid * 0.5;
		vec2 cell = dot(a, a) < dot(b, b) ? a : b;
		vec2 fold = abs(cell);
		float reach = max(fold.x, dot(fold, grid * 0.5));
		float blur = max(fwidth(q.x), fwidth(q.y));
		hole = mix(1.0 - smoothstep(0.37 - blur, 0.37 + blur, reach), 0.55, smoothstep(0.35, 0.9, blur));
		base = mix(base, vec3(0.002), hole);
		rough = mix(rough, 1.0, hole);
		shine *= 1.0 - hole;
	} else if (near > 0.0 && kind == 1) {
		// Two-by-two twill: each tow is a small rounded bar that catches light its own way.
		vec2 q = p * 420.0;
		near *= 1.0 - smoothstep(0.35, 0.9, max(fwidth(q.x), fwidth(q.y)));
		vec2 cell = floor(q);
		vec2 in_cell = fract(q) - 0.5;
		bool warp = mod(cell.x + cell.y, 4.0) < 2.0;
		float bow = (warp ? in_cell.x : in_cell.y) * near;
		NORMAL = normalize(NORMAL + (warp ? u : v) * bow * 0.55 + (warp ? v : u) * near * 0.10);
		base *= mix(1.0, warp ? 1.35 : 0.65, near);
		shine = 0.6;
	} else if (near > 0.0 && grain > 0.0) {
		vec2 q = p * scale;
		float s = 1.5 / 512.0;
		vec4 pick = kind == 4 ? vec4(0.0, 1.0, 0.0, 0.0) : (kind == 0 ? vec4(0.0, 0.0, 1.0, 0.0) : vec4(1.0, 0.0, 0.0, 0.0));
		float here = dot(texture(detail_tex, q), pick);
		vec2 slope = vec2(dot(texture(detail_tex, q + vec2(s, 0.0)), pick), dot(texture(detail_tex, q + vec2(0.0, s)), pick)) - here;
		NORMAL = normalize(NORMAL - (u * slope.x + v * slope.y) * grain * near * 6.0);
		base *= mix(1.0, 0.62 + 0.62 * here, near * min(grain, 1.0));
	}
	if (kind == 2 || kind == 4) {
		// Fibres standing up catch light at the edge.
		float rim = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
		base += (base * 0.9 + 0.012) * rim;
		shine = 0.2;
	}
	// Handling marks: uneven colour, dull patches, bright scratches.
	base *= 0.94 + 0.12 * broad.b;
	rough = clamp(rough + (broad.b - 0.5) * 0.45 * rough, 0.04, 1.0);
	if (wear > 0.0) {
		float scratch = texture(detail_tex, p * 5.0).a * wear * near;
		rough = mix(rough, 0.55, scratch * 0.7);
		base = mix(base, mix(base * 1.7 + 0.03, vec3(0.5), metallic), scratch * 0.5);
	}

	float occlusion = COLOR.r;
	if (outside > 0.5 && dirt > 0.0) {
		float lump = texture(mud_tex, p * 1.7).a;
		float cover = outside > 1.5 ? 0.85 : 1.0 - smoothstep(0.15, dirt_height - 0.15, spot.y);
		float mud = (1.0 - hole) * smoothstep(0.55, 1.0, cover * dirt * 1.2 + (lump - 0.5) * 0.7 + (1.0 - occlusion) * 0.25 * dirt);
		mud = max(mud, dirt * 0.22 * cover * (1.0 - hole));
		base = mix(base, mud_color * (0.65 + 0.4 * lump), mud);
		rough = mix(rough, 0.96, mud);
		metal *= 1.0 - mud;
		light *= 1.0 - mud * 0.5;
	}
	if (coat > 0.0) {
		// Packed into the grooves, and rubbed off where the tyre meets the road.
		float lump = texture(mud_tex, p * 2.3 + 0.2).a;
		float cover = coat * clamp(mix(0.42, 1.0, 1.0 - occlusion) + (lump - 0.5) * 0.9, 0.0, 1.0);
		base = mix(base, coat_color * (0.62 + 0.45 * lump), cover);
		rough = mix(rough, 0.97, cover);
		metal *= 1.0 - cover;
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = shine;
	EMISSION = light + (outside < 0.5 ? base * bounce * (1.0 - metal) * mix(0.25, 1.0, occlusion) * (0.75 + 0.25 * facing.y) : vec3(0.0));
	// Light bouncing around the cabin keeps corners from going black.
	AO = mix(outside > 0.5 ? 0.25 : 0.30, 1.0, occlusion);
	AO_LIGHT_AFFECT = 0.15;
}
