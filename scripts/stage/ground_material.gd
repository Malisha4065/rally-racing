class_name GroundMaterial
extends ShaderMaterial
## Ground shader with procedural textures.


func _init(def: StageDef) -> void:
	shader = load("res://shaders/ground.gdshader")
	set_shader_parameter("half_width", def.half_width)
	set_shader_parameter("noise_tex", _texture(3, 0.012, 5, 256))
	set_shader_parameter("grain_tex", _texture(9, 0.055, 4, 256))


func _texture(seed_value: int, frequency: float, octaves: int, size: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(size, size)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
