shader_type spatial;
// Boulders with snow lying on top. COLOR.r = occlusion.

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_surface : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 up = normalize(world_normal);
	vec3 share = pow(abs(up), vec3(4.0));
	share /= share.x + share.y + share.z;
	vec3 p = world_pos / 2.3;
	vec4 rock = texture(rock_albedo, p.zy) * share.x + texture(rock_albedo, p.xz) * share.y + texture(rock_albedo, p.xy) * share.z;
	vec4 surface = texture(rock_surface, p.zy) * share.x + texture(rock_surface, p.xz) * share.y + texture(rock_surface, p.xy) * share.z;
	float snow = smoothstep(0.30, 0.52, up.y + (rock.a - 0.5) * 0.5);
	// A glaze of ice in the cracks and down the sides.
	float glaze = smoothstep(0.55, 0.25, rock.a) * 0.45;
	vec3 stone = mix(vec3(dot(rock.rgb, vec3(0.33))), rock.rgb, 0.5) * vec3(0.94, 0.99, 1.08);
	stone = mix(stone, vec3(0.50, 0.60, 0.70), glaze);
	ALBEDO = mix(stone * mix(0.6, 1.0, COLOR.r), vec3(0.83, 0.87, 0.93), snow);
	ROUGHNESS = mix(mix(surface.b, 0.25, glaze), 0.8, snow);
	AO = mix(surface.a * COLOR.r, 1.0, snow);
	SPECULAR = 0.4;
	vec2 bump = (surface.rg * 2.0 - 1.0) * (1.0 - snow);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump.x, 0.0, -bump.y, 0.0)).xyz * 0.7);
}
