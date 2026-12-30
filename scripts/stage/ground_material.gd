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
		"snow": "snow",
		"rock": "rock",
		"packed": "packed_snow",
		"tarmac": "tarmac",
	},
}
const SHADERS := {
	StageDef.Biome.FOREST: "ground",
	StageDef.Biome.DESERT: "desert_ground",
	StageDef.Biome.WINTER: "winter_ground",
}
const EXPOSURE := 0.010  ## Seconds. Longer smears the road more.
const MOST_SMEAR := 0.45  ## Metres.

var _smear := Vector2.ZERO


func _init(def: StageDef) -> void:
	shader = load("res://shaders/%s.gdshader" % SHADERS[def.biome])
	set_shader_parameter("half_width", def.half_width)
	set_shader_parameter("noise_tex", _noise(3, 0.012, 5, 256))
	var layers: Dictionary = LAYERS[def.biome]
	for layer: String in layers:
		for map: String in ["albedo", "surface"]:
			set_shader_parameter("%s_%s" % [layer, map],
					load("res://assets/textures/%s_%s.webp" % [layers[layer], map]))


## Tells the ground where the lake is, and where the gallery keeps light out.
func set_plan(plan: PassPlan) -> void:
	set_shader_parameter("lake", Vector4(plan.lake.x, plan.lake.z, PassPlan.LAKE_RADIUS * 1.25, plan.lake.y if plan.has_lake else -1.0e6))
	set_shader_parameter("gallery", plan.gallery)


## Shade of cliffs and hills, for the ground beyond the real shadows.
func set_shade(shade: SunShade) -> void:
	set_shader_parameter("far_shade", shade.texture)
	set_shader_parameter("shade_area", Vector4(shade.area.position.x, shade.area.position.y,
			1.0 / shade.area.size.x, 1.0 / shade.area.size.y))


## Metres to which the sun casts real shadows.
func set_shadow_reach(metres: float) -> void:
	set_shader_parameter("shadow_reach", metres)


## How far the ground close to the camera is smeared, for a sense of speed.
## velocity: of the camera, zero for a sharp picture.
func set_smear(velocity: Vector3) -> void:
	var smear := (Vector2(velocity.x, velocity.z) * EXPOSURE).limit_length(MOST_SMEAR)
	if smear.distance_squared_to(_smear) > 0.0001 or (smear == Vector2.ZERO and _smear != smear):
		_smear = smear
		set_shader_parameter("smear", smear)


func _noise(seed_value: int, frequency: float, octaves: int, size: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image := noise.get_seamless_image(size, size)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
