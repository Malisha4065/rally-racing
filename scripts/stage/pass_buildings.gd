class_name PassBuildings
extends Node3D
## Builds what PassPlan has planned: the snow gallery, stone walls, and the
## houses, fences and straw bales of the village.

const GROUP := 160.0  ## Metres on the map whose houses are drawn together.
const WALL_PIECE := 60.0
const PITCH := 4.0  ## Between the pillars of the gallery.
const CEILING := 5.05
const WALL_HEIGHT := 0.95

## Surfaces of the models, and how the building shader draws each.
const LOOKS := {
	"planks": {"picture": "planks", "metres": 2.5, "bumps": 1.0, "color": Color(0.62, 0.50, 0.42), "aged": Color(0.62, 0.60, 0.60)},
	"stone": {"picture": "masonry", "metres": 2.5, "bumps": 1.0, "color": Color(0.86, 0.86, 0.88)},
	"concrete": {"picture": "concrete", "metres": 4.5, "bumps": 0.8, "color": Color(0.90, 0.92, 0.95)},
	"wood": {"picture": "planks", "metres": 1.7, "bumps": 0.6, "color": Color(0.46, 0.38, 0.34), "aged": Color(0.7, 0.7, 0.72)},
	"snow": {"picture": "snow", "metres": 4.7, "bumps": 0.6, "color": Color(1.0, 1.0, 1.0), "snow": 0.0, "shine": 0.35},
	"window": {"glow": 1.7, "roughness": 0.12, "snow": 0.0, "shine": 0.5},
	"lamp": {"glow": 5.0, "roughness": 0.3, "snow": 0.0},
	"paint": {"is_painted": true, "roughness": 0.62},
	"plaster": {"picture": "snow", "metres": 3.1, "color": Color(0.93, 0.89, 0.82), "roughness": 0.9},
	"shingle": {"picture": "planks", "metres": 1.4, "bumps": 1.0, "color": Color(0.30, 0.30, 0.33), "snow": 0.0},
	"metal": {"color": Color(0.10, 0.10, 0.11), "roughness": 0.45},
	"ice": {"color": Color(0.66, 0.79, 0.88), "roughness": 0.12, "snow": 0.0, "shine": 0.7},
	"cut": {"color": Color(0.64, 0.49, 0.32), "roughness": 0.85, "snow": 0.4},
}

var _path: StagePath
var _plan: PassPlan
var _materials := {}
var _meshes := {}
var _solid := StaticBody3D.new()


func _init(path: StagePath) -> void:
	_path = path
	_plan = path.plan
	_solid.collision_layer = Forest.TRUNK_LAYER
	_solid.collision_mask = 0
	add_child(_solid)
	var scene: Node = load("res://assets/models/village.glb").instantiate()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = part.mesh.duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, _material(part.mesh.surface_get_material(i).resource_name))
		_meshes[String(part.name)] = mesh
	scene.free()
	_place_houses()
	_place_row("fence", _plan.fences, Vector3(4.2, 1.3, 0.16), 240.0)
	_place_row("bales", _plan.bales, Vector3(1.3, 1.25, 0.84), 320.0)
	for wall in _plan.walls:
		_build_wall(wall)
	if _plan.has_gallery():
		_build_gallery()


func _material(look: String) -> ShaderMaterial:
	if _materials.has(look):
		return _materials[look]
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/building.gdshader")
	for setting: String in LOOKS[look]:
		var value: Variant = LOOKS[look][setting]
		if setting == "picture":
			material.set_shader_parameter("picture", load("res://assets/textures/%s_albedo.webp" % value))
			material.set_shader_parameter("relief", load("res://assets/textures/%s_surface.webp" % value))
		else:
			material.set_shader_parameter(setting, value)
	_materials[look] = material
	return material


# --- Village ----------------------------------------------------------------

func _place_houses() -> void:
	var groups := {}  # [model, cell] -> Array of houses
	for house in _plan.houses:
		var key := [house.model, Vector2i((Vector2(house.at.origin.x, house.at.origin.z) / GROUP).floor())]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(house)
		var middle := house.at.translated_local(Vector3(0.0, house.size.y * 0.5 - 1.5, 0.0))
		_add_box(middle, house.size + Vector3(0.0, 3.0, 0.0))
	for key: Array in groups:
		var places: Array[Transform3D] = []
		var paints := PackedFloat32Array()
		for house: PassPlan.House in groups[key]:
			places.append(house.at)
			paints.append(house.paint)
		_draw(_meshes[key[0]], places, 1100.0 if key[0] != "hut" else 600.0, paints)


func _place_row(model: String, places: Array[Transform3D], size: Vector3, reach: float) -> void:
	var groups := {}
	for place in places:
		var key := Vector2i((Vector2(place.origin.x, place.origin.z) / GROUP).floor())
		if not groups.has(key):
			groups[key] = [] as Array[Transform3D]
		groups[key].append(place)
		_add_box(place.translated_local(Vector3(0.0, size.y * 0.5, 0.0)), size)
	for key: Vector2i in groups:
		var paints := PackedFloat32Array()
		for i: int in groups[key].size():
			paints.append(0.05)
		_draw(_meshes[model], groups[key], reach, paints)


func _draw(mesh: Mesh, places: Array[Transform3D], reach: float, paints: PackedFloat32Array) -> void:
	var middle := Vector3.ZERO
	for place in places:
		middle += place.origin / places.size()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		var place := places[i]
		place.origin -= middle
		many.set_instance_transform(i, place)
		many.set_instance_custom_data(i, Color(paints[i], fposmod(paints[i] * 7.3 + place.origin.x * 0.13, 1.0), 0.0))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.position = middle
	instance.visibility_range_end = reach
	add_child(instance)


func _add_box(at: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	shape.transform = at
	_solid.add_child(shape)


# --- Shapes along the road --------------------------------------------------

## Collects surfaces that follow the road, one mesh surface per look.
class Strip:
	var origin := Vector3.ZERO
	var tools := {}

	func quad(look: String, points: Array[Vector3], uvs: Array[Vector2], shades: Array[float], normal := Vector3.ZERO) -> void:
		if not tools.has(look):
			tools[look] = SurfaceTool.new()
			tools[look].begin(Mesh.PRIMITIVE_TRIANGLES)
		var tool: SurfaceTool = tools[look]
		if normal == Vector3.ZERO:
			normal = (points[2] - points[0]).cross(points[1] - points[0]).normalized()
		for i: int in [0, 1, 2, 0, 2, 3]:
			tool.set_normal(normal)
			tool.set_uv(uvs[i])
			tool.set_color(Color(shades[i], 0.0, 0.5))
			tool.add_vertex(points[i] - origin)

	func box(look: String, at: Transform3D, size: Vector3, low := 1.0, high := 1.0) -> void:
		var h := size * 0.5
		for side: Array in [
				[Vector3(-1, 0, 1), Vector3(1, 0, 1), size.x], [Vector3(1, 0, 1), Vector3(1, 0, -1), size.z],
				[Vector3(1, 0, -1), Vector3(-1, 0, -1), size.x], [Vector3(-1, 0, -1), Vector3(-1, 0, 1), size.z]]:
			var a: Vector3 = side[0] * h
			var b: Vector3 = side[1] * h
			quad(look, [at * (a + Vector3.UP * h.y), at * (b + Vector3.UP * h.y), at * (b - Vector3.UP * h.y), at * (a - Vector3.UP * h.y)],
					[Vector2(0, 0), Vector2(side[2], 0), Vector2(side[2], size.y), Vector2(0, size.y)], [high, high, low, low])
		for y: float in [-1.0, 1.0]:
			quad(look, [at * Vector3(-h.x, h.y * y, -h.z * y), at * Vector3(h.x, h.y * y, -h.z * y),
					at * Vector3(h.x, h.y * y, h.z * y), at * Vector3(-h.x, h.y * y, h.z * y)],
					[Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.z), Vector2(0, size.z)],
					[high if y > 0.0 else low, high if y > 0.0 else low, high if y > 0.0 else low, high if y > 0.0 else low])


func _finish(strip: Strip, reach: float) -> void:
	var mesh := ArrayMesh.new()
	for look: String in strip.tools:
		strip.tools[look].set_material(_material(look))
		strip.tools[look].commit(mesh)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = strip.origin
	instance.visibility_range_end = reach
	add_child(instance)


## Level pose on the road: X points right, -Z along it.
func _level(distance: float) -> Transform3D:
	var heading := _path.value_at(_path.headings, distance)
	return Transform3D(Basis(Vector3.UP, -heading), _path.sample(distance))


## Dry stones with rough caps, following the edge of the drop.
func _build_wall(wall: PassPlan.Wall) -> void:
	const STEP := 2.0
	var near := _path.def.half_width + 2.55
	var rng := RandomNumberGenerator.new()
	rng.seed = int(wall.from)
	var from := wall.from
	while from < wall.to:
		var to := minf(from + WALL_PIECE, wall.to)
		var strip := Strip.new()
		strip.origin = _path.sample(from)
		var rows: Array[Array] = []
		var steps := maxi(roundi((to - from) / STEP), 1)
		for i in steps + 1:
			var distance := lerpf(from, to, float(i) / steps)
			var pose := _level(distance)
			var inner := pose * Vector3(near * wall.side, 0.0, 0.0)
			var outer := pose * Vector3((near + 0.5) * wall.side, 0.0, 0.0)
			var foot := _path.ground(inner.x, inner.z).x
			var top := foot + WALL_HEIGHT
			rows.append([Vector3(inner.x, top, inner.z), Vector3(outer.x, top, outer.z), foot - 0.5, foot - 2.2, distance])
		for i in steps:
			var a := rows[i]
			var b := rows[i + 1]
			var u0: float = a[4]
			var u1: float = b[4]
			var a_low := Vector3(a[0].x, a[2], a[0].z)
			var b_low := Vector3(b[0].x, b[2], b[0].z)
			var a_out := Vector3(a[1].x, a[3], a[1].z)
			var b_out := Vector3(b[1].x, b[3], b[1].z)
			_two_sided(strip, wall.side, [a[0], b[0], b_low, a_low], [u0, u1], WALL_HEIGHT + 0.5)
			_two_sided(strip, -wall.side, [a[1], b[1], b_out, a_out], [u0, u1], WALL_HEIGHT + 2.2)
			var middle: Vector3 = (a[0] + a[1] + b[0] + b[1]) / 4.0
			var along: Vector3 = (b[0] - a[0]).normalized()
			var cap := Transform3D(Basis.looking_at(along), middle)
			strip.box("stone", cap.translated_local(Vector3(0, 0.06, 0)), Vector3(0.66, 0.15 + rng.randf() * 0.05, STEP * 0.98))
			strip.box("snow", cap.translated_local(Vector3(0, 0.19, 0)), Vector3(0.58, 0.10 + rng.randf() * 0.09, STEP * 1.02))
			var body := cap.translated_local(Vector3(0, -WALL_HEIGHT * 0.5, 0))
			_add_box(body, Vector3(0.55, WALL_HEIGHT + 0.3, STEP * 1.05))
		_finish(strip, 420.0)
		from = to


## A wall face seen from the road (side 1 = it stands on the right).
func _two_sided(strip: Strip, side: int, points: Array, along: Array, tall: float) -> void:
	var order := [1, 0, 3, 2] if side > 0 else [0, 1, 2, 3]
	var uvs := [Vector2(along[0], 0), Vector2(along[1], 0), Vector2(along[1], tall), Vector2(along[0], tall)]
	var p: Array[Vector3] = []
	var q: Array[Vector2] = []
	for i: int in order:
		p.append(points[i])
		q.append(uvs[i])
	strip.quad("stone", p, q, [1.0, 1.0, 0.7, 0.7])


func _build_gallery() -> void:
	var side := _plan.gallery_side
	var wall := _path.def.half_width + PassPlan.GALLERY_SIDE
	var from := _plan.gallery.x
	var bays := int((_plan.gallery.y - from) / PITCH)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var strip: Strip = null
	for bay in bays:
		if bay % 8 == 0:
			if strip:
				_finish(strip, 900.0)
			strip = Strip.new()
			strip.origin = _path.sample(from + bay * PITCH)
		var d0 := from + bay * PITCH
		var a := _level(d0)
		var b := _level(d0 + PITCH)
		var c := _level(d0 + PITCH * 0.5)
		var length := a.origin.distance_to(b.origin)
		# How deep inside this is, which decides how little light gets in.
		var deep := smoothstep(0.0, 18.0, minf(d0 - from, bays * PITCH - (d0 - from) - PITCH))
		var dark := lerpf(0.75, 0.30, deep)
		var at := func(pose: Transform3D, x: float, y: float) -> Vector3: return pose * Vector3(x * side, y, 0.0)
		var face := func(look: String, x0: float, y0: float, x1: float, y1: float, s0: float, s1: float, wide: float) -> void:
			var points: Array[Vector3] = [at.call(a, x0, y0), at.call(b, x0, y0), at.call(b, x1, y1), at.call(a, x1, y1)]
			var uvs: Array[Vector2] = [Vector2(d0, 0), Vector2(d0 + PITCH, 0), Vector2(d0 + PITCH, wide), Vector2(d0, wide)]
			var shades: Array[float] = [s0, s0, s1, s1]
			if side > 0:
				points.reverse()
				uvs.reverse()
				shades.reverse()
			strip.quad(look, points, uvs, shades)
		# Seen from inside: the wall against the mountain, then the ceiling.
		face.call("concrete", wall, CEILING, wall, -0.6, dark * 0.8, dark, CEILING + 0.6)
		face.call("concrete", -wall - 0.55, CEILING - 0.12, wall, CEILING, lerpf(dark, 0.8, 0.5), dark * 0.7, wall * 2.0)
		# Outside: the edge of the roof, and deep snow on top of it.
		face.call("concrete", -wall - 0.55, CEILING + 0.52, -wall - 0.55, CEILING - 0.12, 1.0, 0.85, 0.64)
		var lip_a := rng.randf_range(0.0, 0.08)
		face.call("snow", -wall - 0.40, CEILING + 1.0 + lip_a, -wall - 0.66, CEILING + 0.50, 1.0, 0.9, 0.5)
		face.call("snow", wall + 2.6, PassPlan.GALLERY_TOP + 0.62, -wall - 0.40, CEILING + 1.0 + lip_a, 1.0, 1.0, wall * 2.0 + 3.0)
		# Beam, pillar and the low wall between the pillars.
		strip.box("concrete", a.translated_local(Vector3(0.0, CEILING - 0.28, 0.0)), Vector3(wall * 2.0 + 0.9, 0.5, 0.42), dark, dark * 0.7)
		var pillar := a.translated_local(Vector3((-wall - 0.25) * side, 0.0, 0.0))
		strip.box("concrete", pillar.translated_local(Vector3(0, (CEILING - 3.5) * 0.5, 0)), Vector3(0.55, CEILING + 3.5, 0.62), 0.9, lerpf(0.9, dark, 0.4))
		var rail := c.translated_local(Vector3((-wall - 0.25) * side, 0.0, 0.0))
		rail.basis = Basis.looking_at((b.origin - a.origin).normalized())
		strip.box("concrete", rail.translated_local(Vector3(0, -1.15, 0)), Vector3(0.34, 3.9, length * 1.05), 0.9, 0.95)
		strip.box("snow", rail.translated_local(Vector3(0.02, 0.85, 0)), Vector3(0.30, 0.12, length))
		_add_box(rail.translated_local(Vector3(0, 0.0, 0)), Vector3(0.4, 1.7, length * 1.05))
		_add_box(pillar.translated_local(Vector3(0, 2.4, 0)), Vector3(0.55, 5.2, 0.62))
		var mountain := c.translated_local(Vector3((wall + 0.4) * side, CEILING * 0.5, 0.0))
		mountain.basis = rail.basis
		_add_box(mountain, Vector3(0.8, CEILING + 1.0, length * 1.06))
		_add_box(c.translated_local(Vector3(0, CEILING + 0.3, 0)), Vector3(wall * 2.0 + 1.0, 0.6, length * 1.05))
		if bay % 3 == 1:
			strip.box("lamp", c.translated_local(Vector3((wall - 0.35) * side, CEILING - 0.35, 0.0)), Vector3(0.16, 0.10, 1.3), 1.0, 1.0)
		# Icicles where melt water drips from the edge.
		for i in rng.randi_range(2, 7):
			var size := rng.randf_range(0.15, 0.75)
			var spot := a.interpolate_with(b, rng.randf()).translated_local(Vector3((-wall - 0.56) * side, CEILING - 0.10 - size * 0.5, 0.0))
			strip.box("ice", spot, Vector3(0.035, size, 0.035))
	_finish(strip, 900.0)
	for end: Array in [[from, 1.0], [from + bays * PITCH, -1.0]]:
		_build_portal(_level(end[0]), end[1], wall, side)


## The end of the gallery: a frame, with a wing that holds back the mountain.
func _build_portal(pose: Transform3D, way: float, wall: float, side: int) -> void:
	var strip := Strip.new()
	strip.origin = pose.origin
	strip.box("concrete", pose.translated_local(Vector3(0.0, CEILING + 0.22, way * -0.1)), Vector3(wall * 2.0 + 2.1, 1.05, 0.7), 0.95, 1.0)
	strip.box("snow", pose.translated_local(Vector3(0.0, CEILING + 0.93, way * -0.1)), Vector3(wall * 2.0 + 2.0, 0.38, 0.74))
	for x: float in [-wall - 0.35, wall + 0.55]:
		strip.box("concrete", pose.translated_local(Vector3(x * side, (CEILING - 3.4) * 0.5, way * -0.1)), Vector3(1.0 if x > 0.0 else 0.75, CEILING + 3.4, 0.7), 0.9, 0.95)
	var wing := pose.translated_local(Vector3((wall + 2.9) * side, 1.6, way * 0.1))
	strip.box("concrete", wing, Vector3(4.4, 8.6, 0.6), 0.95, 1.0)
	strip.box("snow", wing.translated_local(Vector3(0, 4.42, 0)), Vector3(4.4, 0.26, 0.66))
	_finish(strip, 1200.0)
	_add_box(wing, Vector3(5.4, 8.6, 0.7))
	var words := Label3D.new()
	words.text = "VARNHOLT GALLERY  %d m" % int(PassPlan.GALLERY_LENGTH)
	words.font_size = 96
	words.pixel_size = 0.0052
	words.outline_size = 0
	words.modulate = Color(0.10, 0.11, 0.13)
	words.shaded = true
	words.double_sided = false
	words.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	words.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	words.visibility_range_end = 400.0
	var face := pose.translated_local(Vector3(0.0, CEILING + 0.24, way * 0.27))
	words.transform = face if way > 0.0 else face * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	add_child(words)
