class_name DaySky
extends Node3D
## Photographed sky with a matching sun, shadows, haze and tone mapping.

## Where the sun is in partly_cloudy.hdr, from blender/find_sun.py.
const SUN_ACROSS := 0.5996
const SUN_HEIGHT := 37.8

var sun := DirectionalLight3D.new()
var environment := Environment.new()


## turn: degrees to rotate the whole sky, which moves the sun around the stage.
func _init(turn := 62.0) -> void:
	var azimuth := (SUN_ACROSS - 0.5) * 360.0 + turn
	sun.rotation_degrees = Vector3(-SUN_HEIGHT, 180.0 - azimuth, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 3.0
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	set_shadows(4, 120.0)
	sun.directional_shadow_fade_start = 0.75
	add_child(sun)

	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/sky/partly_cloudy.hdr")
	var sky := Sky.new()
	sky.sky_material = panorama
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.sky_rotation.y = deg_to_rad(-turn)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.14
	environment.adjustment_saturation = 1.04
	environment.glow_enabled = true
	environment.glow_intensity = 0.35
	environment.glow_bloom = 0.03
	environment.ssao_enabled = true
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 1.6
	# Blue haze that thickens with distance and settles in the valleys.
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.56, 0.65, 0.74)
	environment.fog_sun_scatter = 0.12
	environment.fog_density = 0.00075
	environment.fog_aerial_perspective = 0.35
	environment.fog_sky_affect = 0.0
	environment.fog_height = -35.0
	environment.fog_height_density = 0.012
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func set_shadows(splits: int, reach: float) -> void:
	sun.directional_shadow_max_distance = reach
	if splits == 4:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_split_1 = 0.07
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.48
	elif splits == 1:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		# The first one ends 8 m away, fine enough to keep sun out of the cabin.
		sun.directional_shadow_split_1 = 8.0 / reach
	# Coarser shadow maps need more bias to avoid striping.
	sun.shadow_bias = 0.05 if splits > 1 else 0.12
	sun.shadow_normal_bias = 1.2 if splits > 1 else 2.2
