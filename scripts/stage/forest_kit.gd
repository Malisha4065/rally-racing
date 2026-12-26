class_name ForestKit
extends RefCounted
## Loads the Blender plants of a landscape and gives them their game materials.

## Four trees each. picture_room: how much wider than the reach of a tree its
## distant picture is. match: makes the pictures look like the 3D trees.
const COUNTRIES := {
	StageDef.Biome.FOREST: {
		"model": "forest", "atlas": "foliage", "pictures": "impostors", "stone": "rock",
		"trees": ["spruce_a", "spruce_b", "pine_a", "pine_b"],
		"picture_room": 2.0, "match": Vector3(0.70, 0.75, 1.22),
	},
	StageDef.Biome.DESERT: {
		"model": "desert", "atlas": "desert_foliage", "pictures": "desert_impostors", "stone": "sandstone",
		"trees": ["column_a", "column_b", "yucca_a", "yucca_b"],
		"picture_room": 4.0, "match": Vector3(0.95, 0.95, 0.95),
	},
	StageDef.Biome.WINTER: {
		"model": "winter", "atlas": "winter_foliage", "pictures": "winter_impostors", "stone": "rock",
		"trees": ["spruce_a", "spruce_b", "pine_a", "pine_b"],
		"picture_room": 2.0, "match": Vector3(0.62, 0.68, 0.76),
	},
}
## Snow is the same white on every tree, so they differ less in colour.
const SNOWY_TINTS := [Vector3(0.88, 0.91, 0.95), Vector3(1.05, 1.03, 1.0)]

var near_to := 26.0  ## Full-detail trees end here (metres).
var far_to := 1300.0  ## Distant trees have faded out by here.
var mid_from := 23.5  ## Simpler trees start to show here,
var mid_to := 135.0  ## Simpler trees end here, pictures take over.
var shade_to := 120.0  ## Trees cast shadows up to here.
var plants_to := 58.0  ## Undergrowth fades out by here,
var roadside_to := 58.0  ## or by here when it grows beside the road.
var trees: Array  ## Names of the four kinds of tree.
var meshes := {}  ## Name -> Mesh with materials.
var impostor: Mesh
var tree_heights := PackedFloat32Array()  ## Impostor picture height per tree.

var _materials := {}  ## Material -> which distance range it follows.


func _init(biome := StageDef.Biome.FOREST) -> void:
	var country: Dictionary = COUNTRIES[biome]
	var is_desert := biome == StageDef.Biome.DESERT
	var is_winter := biome == StageDef.Biome.WINTER
	trees = country.trees
	var scene: Node = load("res://assets/models/%s.glb" % country.model).instantiate()
	var rock := StandardMaterial3D.new()
	rock.albedo_texture = load("res://assets/textures/%s_albedo.webp" % country.stone)
	rock.uv1_triplanar = true
	rock.uv1_scale = Vector3.ONE * 0.6
	rock.roughness = 0.9
	if is_desert:
		# Layers stay level across a boulder, whichever way it is turned.
		rock.uv1_world_triplanar = true
		rock.uv1_scale = Vector3.ONE * 0.3
		rock.normal_enabled = true
		rock.normal_texture = load("res://assets/textures/sandstone_surface.webp")
		rock.vertex_color_use_as_albedo = false
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.62, 0.45, 0.27)
	wood.roughness = 0.85
	if is_desert:
		wood.albedo_color = Color(0.66, 0.57, 0.47)  # Bleached by the sun.
	if is_winter:
		wood.albedo_color = Color(0.70, 0.62, 0.52)
	var snowy_rock := ShaderMaterial.new()
	snowy_rock.shader = load("res://shaders/snowy_rock.gdshader")
	snowy_rock.set_shader_parameter("rock_albedo", rock.albedo_texture)
	snowy_rock.set_shader_parameter("rock_surface", load("res://assets/textures/rock_surface.webp"))
	var pole := ShaderMaterial.new()
	pole.shader = load("res://shaders/marker_pole.gdshader")
	# Only ever drawn into the shadow map, so it needs no texture or shader.
	var shade := StandardMaterial3D.new()
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = part.mesh.duplicate()
		var role := "plants"
		if part.name.ends_with("_near"):
			role = "near"
		elif part.name.ends_with("_mid"):
			role = "mid"
		for i in mesh.get_surface_count():
			match part.mesh.surface_get_material(i).resource_name:
				"foliage", "grass":
					var is_grass: bool = part.mesh.surface_get_material(i).resource_name == "grass"
					var leaves := _shader("foliage", role)
					leaves.set_shader_parameter("atlas", load("res://assets/textures/%s.png" % country.atlas))
					leaves.set_shader_parameter("is_grass", is_grass)
					if is_desert:
						leaves.set_shader_parameter("young_grass", Color(0.62, 0.50, 0.29))
						leaves.set_shader_parameter("old_grass", Color(0.72, 0.56, 0.36))
					if is_winter:
						leaves.set_shader_parameter("young_grass", Color(0.56, 0.47, 0.33))
						leaves.set_shader_parameter("old_grass", Color(0.68, 0.61, 0.49))
						leaves.set_shader_parameter("tint_from", SNOWY_TINTS[0])
						leaves.set_shader_parameter("tint_to", SNOWY_TINTS[1])
						leaves.set_shader_parameter("is_snowy", role != "plants" and not is_grass)
					if role == "plants":
						leaves.set_shader_parameter("fade_length", 18.0)
						leaves.set_shader_parameter("wind", 0.3)
					mesh.surface_set_material(i, leaves)
				"bark":
					var bark := _shader("trunk", "props" if role == "plants" else role)
					bark.set_shader_parameter("bark_albedo", load("res://assets/textures/bark_albedo.webp"))
					bark.set_shader_parameter("bark_surface", load("res://assets/textures/bark_surface.webp"))
					bark.set_shader_parameter("snow", 1.0 if is_winter else 0.0)
					mesh.surface_set_material(i, bark)
				"skin":
					var skin := _shader("cactus", role)
					if role == "plants":
						skin.set_shader_parameter("fade_length", 18.0)
					mesh.surface_set_material(i, skin)
				"shade":
					mesh.surface_set_material(i, shade)
				"rock":
					mesh.surface_set_material(i, snowy_rock if is_winter else rock)
				"pole":
					mesh.surface_set_material(i, pole)
				"wood":
					mesh.surface_set_material(i, wood)
		meshes[String(part.name)] = mesh
		if role == "mid":
			meshes[part.name.replace("_mid", "_leafy")] = _leafy(mesh)
	scene.free()

	for tree: String in trees:
		tree_heights.append(_picture_height(meshes[tree + "_near"], country.picture_room))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 1.0)
	quad.center_offset = Vector3(0.0, 0.5, 0.0)
	var pictures := _shader("impostor", "far")
	pictures.set_shader_parameter("pictures", load("res://assets/textures/%s.png" % country.pictures))
	pictures.set_shader_parameter("match_color", country.match)
	if is_winter:
		pictures.set_shader_parameter("tint_from", SNOWY_TINTS[0])
		pictures.set_shader_parameter("tint_to", SNOWY_TINTS[1])
	quad.material = pictures
	impostor = quad
	set_ranges(near_to, mid_to, plants_to, far_to)


## A copy that shows at any distance, for casting shadows.
func _leafy(mesh: ArrayMesh) -> Mesh:
	var copy: ArrayMesh = mesh.duplicate()
	for i in copy.get_surface_count():
		var material: ShaderMaterial = copy.surface_get_material(i).duplicate()
		_materials[material] = "props"
		copy.surface_set_material(i, material)
	return copy


## Same rule as frame_height() in blender/make_forest.py and make_desert.py.
func _picture_height(mesh: Mesh, room: float) -> float:
	var top := 0.0
	var reach := 0.0
	for i in mesh.get_surface_count():
		for vertex: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			top = maxf(top, vertex.y)
			reach = maxf(reach, Vector2(vertex.x, vertex.z).length())
	return maxf(top, reach * room) * 1.01


func _shader(file: String, role: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/%s.gdshader" % file)
	_materials[material] = role
	return material


func set_ranges(near: float, mid: float, plants: float, far: float, roadside := 0.0, shade := INF) -> void:
	near_to = near
	mid_to = mid
	shade_to = minf(shade, mid)
	plants_to = plants
	roadside_to = maxf(plants, roadside)
	far_to = far
	var near_blend := minf(near * 0.3, 2.5)  # These two look alike, and grain shows up close.
	var mid_blend := mid * 0.3
	mid_from = near - near_blend
	for material: ShaderMaterial in _materials:
		var span := Vector2(0.0, 100000.0)
		var blend := Vector2.ONE
		match _materials[material]:
			"near":
				span = Vector2(0.0, near)
				blend = Vector2(1.0, near_blend)
			"mid":
				span = Vector2(near, mid)
				blend = Vector2(near_blend, mid_blend)
			"far":
				span = Vector2(mid, far)
				blend = Vector2(mid_blend, far * 0.2)
			"plants":
				span = Vector2(0.0, plants)
				material.set_shader_parameter("roadside_to", roadside_to)
		material.set_shader_parameter("show_from", span.x)
		material.set_shader_parameter("show_to", span.y)
		material.set_shader_parameter("blend_from", blend.x)
		material.set_shader_parameter("blend_to", blend.y)


func set_viewer(viewer: Vector3) -> void:
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("viewer", viewer)
