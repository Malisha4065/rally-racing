class_name GroundMaterial
extends ShaderMaterial
## Ground shader with scanned forest and gravel textures.

const LAYERS := {
	"moss": "moss",
	"litter": "needle_litter",
	"rock": "rock",
	"loose": "gravel_loose",
	"packed": "gravel_packed",
}


func _init(def: StageDef) -> void:
	shader = load("res://shaders/ground.gdshader")
	set_shader_parameter("half_width", def.half_width)
	set_shader_parameter("noise_tex", _noise(3, 0.012, 5, 256))
	for layer: String in LAYERS:
		for map: String in ["albedo", "surface"]:
			set_shader_parameter("%s_%s" % [layer, map],
					load("res://assets/textures/%s_%s.webp" % [LAYERS[layer], map]))


func _noise(seed_value: int, frequency: float, octaves: int, size: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(size, size)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
