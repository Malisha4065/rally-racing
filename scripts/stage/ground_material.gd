class_name GroundMaterial
extends ShaderMaterial
## Ground shader of a stage's landscape, with its textures.

const LAYERS := {
	StageDef.Biome.FOREST: {
		"moss": "moss",
		"litter": "needle_litter",
		"rock": "rock",
		"loose": "gravel_loose",
		"packed": "gravel_packed",
	},
	StageDef.Biome.DESERT: {
		"sand": "sand",
		"rock": "sandstone",
		"loose": "gravel_loose",
		"packed": "gravel_packed",
	},
	StageDef.Biome.WINTER: {
		"moss": "moss",
		"litter": "needle_litter",
		"rock": "rock",
		"loose": "gravel_loose",
		"packed": "gravel_packed",
	},
}
## Until it has snow, the mountain pass looks like the forest.
const SHADERS := {
	StageDef.Biome.FOREST: "ground",
	StageDef.Biome.DESERT: "desert_ground",
	StageDef.Biome.WINTER: "ground",
}


func _init(def: StageDef) -> void:
	shader = load("res://shaders/%s.gdshader" % SHADERS[def.biome])
	set_shader_parameter("half_width", def.half_width)
	set_shader_parameter("noise_tex", _noise(3, 0.012, 5, 256))
	var layers: Dictionary = LAYERS[def.biome]
	for layer: String in layers:
		for map: String in ["albedo", "surface"]:
			set_shader_parameter("%s_%s" % [layer, map],
					load("res://assets/textures/%s_%s.webp" % [layers[layer], map]))


## Shade of cliffs and hills, for the ground beyond the real shadows.
func set_shade(shade: SunShade) -> void:
	set_shader_parameter("far_shade", shade.texture)
	set_shader_parameter("shade_area", Vector4(shade.area.position.x, shade.area.position.y,
			1.0 / shade.area.size.x, 1.0 / shade.area.size.y))


## Metres to which the sun casts real shadows.
func set_shadow_reach(metres: float) -> void:
	set_shader_parameter("shadow_reach", metres)


func _noise(seed_value: int, frequency: float, octaves: int, size: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(size, size)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
