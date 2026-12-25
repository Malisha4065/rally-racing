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
}
const SHADERS := {
	StageDef.Biome.FOREST: "ground",
	StageDef.Biome.DESERT: "desert_ground",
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


func _noise(seed_value: int, frequency: float, octaves: int, size: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(size, size)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
