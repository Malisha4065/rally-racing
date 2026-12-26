class_name DaySky
extends Node3D
## Sky with a matching sun, shadows, haze and tone mapping. A photograph over
## the forest, a drawn one over the desert and the mountain pass.

## Where the sun is in partly_cloudy.hdr, from blender/find_sun.py.
const SUN_ACROSS := 0.5996
const SUN_HEIGHT := 37.8

## Direction of the light under a drawn sky, in degrees.
const SUNS := {
	StageDef.Biome.DESERT: Vector3(-31.0, 118.0, 0.0),
	StageDef.Biome.WINTER: Vector3(-17.0, 104.0, 0.0),
}

var sun := DirectionalLight3D.new()
var environment := Environment.new()


## turn: degrees to rotate the whole sky, which moves the sun around the stage.
func _init(biome := StageDef.Biome.FOREST, turn := 62.0) -> void:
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
	if biome == StageDef.Biome.DESERT:
		_make_desert(sky)
	elif biome == StageDef.Biome.WINTER:
		_make_winter(sky)
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


## Points from the ground to the sun of a drawn sky.
static func to_sun(biome: StageDef.Biome) -> Vector3:
	return Basis.from_euler(SUNS[biome] * PI / 180.0).z


## A lower and warmer sun in a clear sky, with dust in the air.
func _make_desert(sky: Sky) -> void:
	_draw_sky(sky, {})
	sun.rotation_degrees = SUNS[StageDef.Biome.DESERT]
	sun.light_color = Color(1.0, 0.89, 0.72)
	sun.light_energy = 3.3
	environment.ambient_light_energy = 0.75
	environment.fog_light_color = Color(0.80, 0.71, 0.63)
	environment.fog_sun_scatter = 0.18
	environment.fog_density = 0.00055
	environment.fog_aerial_perspective = 0.3
	environment.fog_height_density = 0.0


## A low sun that warms the snow, and a deep blue sky that fills the shadows.
func _make_winter(sky: Sky) -> void:
	_draw_sky(sky, {
		"zenith": Color(0.12, 0.29, 0.62), "middle": Color(0.38, 0.58, 0.83),
		"horizon": Color(0.80, 0.84, 0.90), "ground": Color(0.70, 0.76, 0.85),
		"glow": Vector3(1.0, 0.86, 0.68), "cloud": Vector3(1.0, 0.96, 0.92),
		"cloudiness": 0.05, "brightness": 1.1,
	})
	sun.rotation_degrees = SUNS[StageDef.Biome.WINTER]
	sun.light_color = Color(1.0, 0.84, 0.66)
	sun.light_energy = 3.0
	environment.ambient_light_energy = 0.62
	environment.fog_light_color = Color(0.66, 0.76, 0.90)
	environment.fog_sun_scatter = 0.22
	environment.fog_density = 0.00042
	environment.fog_aerial_perspective = 0.3
	environment.fog_height_density = 0.0
	environment.adjustment_contrast = 1.18
	environment.adjustment_saturation = 1.10


func _draw_sky(sky: Sky, colours: Dictionary) -> void:
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/drawn_sky.gdshader")
	for part: String in colours:
		look.set_shader_parameter(part, colours[part])
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(256, 256)
	image.generate_mipmaps()
	look.set_shader_parameter("noise_tex", ImageTexture.create_from_image(image))
	sky.sky_material = look
	environment.sky_rotation = Vector3.ZERO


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
