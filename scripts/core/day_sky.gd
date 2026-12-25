class_name DaySky
extends Node3D
## Sky, sun, fog and tone mapping.

var sun := DirectionalLight3D.new()
var environment := Environment.new()


func _init() -> void:
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 2.2
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)

	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.34, 0.66)
	sky_material.sky_horizon_color = Color(0.68, 0.78, 0.88)
	sky_material.sky_curve = 0.12
	sky_material.ground_horizon_color = Color(0.68, 0.78, 0.88)
	sky_material.ground_bottom_color = Color(0.24, 0.22, 0.18)
	sky_material.sun_angle_max = 12.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.15
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.73, 0.8)
	environment.fog_density = 0.0005
	environment.fog_aerial_perspective = 0.6
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
