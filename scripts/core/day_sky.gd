class_name DaySky
extends Node3D
## Physically based sky, sun, fog and tone mapping.

var sun := DirectionalLight3D.new()
var environment := Environment.new()


func _init() -> void:
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.5
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)

	var sky_material := PhysicalSkyMaterial.new()
	sky_material.turbidity = 6.0
	sky_material.ground_color = Color(0.22, 0.21, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.73, 0.8)
	environment.fog_density = 0.0005
	environment.fog_aerial_perspective = 0.6
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
