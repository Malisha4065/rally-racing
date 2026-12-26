class_name Road
extends Node3D
## Streams the detailed road surface, with collision, along the centreline.

const PIECE := 96.0  ## Metres of road per mesh.
const STEP := 1.0  ## Metres between rows.
const BEHIND := 250.0
const AHEAD := 800.0
const MAX_JOBS := 2
const LOADING_JOBS := 8
const SOLID_PARTS := 3  ## A piece is made solid bit by bit, one per frame.
const REACH := 12.0  ## How far the mesh extends to each side.

class Piece:
	var arrays := []
	var faces := PackedVector3Array()
	var task := -1
	var mesh: MeshInstance3D
	var body: StaticBody3D
	var solid_parts := 0

var path: StagePath
var material: Material
var hurry := false  ## While loading: ignore the per-frame limits.
var _pieces := {}
var _offsets := PackedFloat32Array()


func _init(stage_path: StagePath, ground: Material) -> void:
	path = stage_path
	material = ground
	var w := path.def.half_width
	var across := [0.0, 0.5, 0.8, 1.15, 1.9, w - 0.35, w + 0.5, w + 1.5, w + 2.4, w + 3.6, 9.0, REACH]
	if path.def.biome == StageDef.Biome.WINTER:  # Finer where the snowbanks are.
		across = [0.0, 0.8, 1.6, w - 0.7, w + 0.3, w + 0.65, w + 1.0, w + 1.5, w + 2.1, w + 2.9, w + 4.2, 9.2, REACH]
	for offset: float in across:
		_offsets.append(offset)
		if offset > 0.0:
			_offsets.insert(0, -offset)


func _exit_tree() -> void:
	for piece: Piece in _pieces.values():
		if piece.task >= 0:
			WorkerThreadPool.wait_for_task_completion(piece.task)


## Loads the road around a distance along the stage. Call every frame.
func stream(distance: float) -> void:
	var last := int(ceil(path.road_length() / PIECE)) - 1
	var from := clampi(int((distance - BEHIND) / PIECE), 0, last)
	var to := clampi(int((distance + AHEAD) / PIECE), 0, last)
	var running := 0
	var built := false
	for piece: Piece in _pieces.values():
		if piece.mesh and piece.solid_parts < SOLID_PARTS:
			_make_solid(piece)
			built = true
			break
	for index: int in _pieces.keys():
		var piece: Piece = _pieces[index]
		if piece.task >= 0:
			if (built and not hurry) or not WorkerThreadPool.is_task_completed(piece.task):
				running += 1
				continue
			WorkerThreadPool.wait_for_task_completion(piece.task)
			piece.task = -1
			_build(piece)
			built = true
		if index < from or index > to:
			piece.mesh.queue_free()
			if piece.body:
				piece.body.queue_free()
			_pieces.erase(index)
	var here := clampi(int(distance / PIECE), from, to)
	for ring in to - from + 1:
		for index: int in [here + ring, here - ring]:
			if running >= (LOADING_JOBS if hurry else MAX_JOBS):
				return
			if index < from or index > to or _pieces.has(index):
				continue
			var piece := Piece.new()
			_pieces[index] = piece
			piece.task = WorkerThreadPool.add_task(_compute.bind(piece, index))
			running += 1


func is_ready_at(distance: float) -> bool:
	var piece: Piece = _pieces.get(int(distance / PIECE))
	return piece != null and piece.solid_parts == SOLID_PARTS


## Runs on a worker thread.
func _compute(piece: Piece, index: int) -> void:
	var start := index * PIECE
	var length := minf(PIECE, path.road_length() - start)
	var rows := int(length / STEP) + 1
	var columns := _offsets.size()
	var edge := path.def.half_width + 0.5
	var is_winter := path.def.biome == StageDef.Biome.WINTER
	# Snowbanks are soft, so cars collide with the ground under them.
	var firm := PackedVector3Array()
	# One extra row on each side gives seamless normals.
	var wide := PackedVector3Array()
	wide.resize((rows + 2) * columns)
	var sides := PackedFloat32Array()
	sides.resize(columns)
	for r in rows + 2:
		var distance := clampf(start + (r - 1) * STEP, 0.0, path.road_length())
		var centre := path.sample(distance)
		var heading := path.value_at(path.headings, distance)
		var curvature := path.value_at(path.curvatures, distance)
		var right := Vector3(cos(heading), 0.0, sin(heading))
		for c in columns:
			var offset := _offsets[c]
			# On the inside of a tight bend, stop before the rows cross over.
			if offset * curvature > 0.9:
				offset = 0.9 / curvature
			var at := centre + right * offset
			var side := absf(offset)
			var on_road := path.surface_height(distance, offset)
			if side <= edge:
				at.y = on_road
			else:
				var blend := smoothstep(edge, edge + 1.6, side)
				at.y = lerpf(on_road, path.ground(at.x, at.z).x, blend)
				if c == 0 or c == columns - 1:
					at.y -= 0.12
			if is_winter:
				if r > 0 and r <= rows:
					firm.append(at)
				at.y += path.snowbank(distance, signi(int(signf(offset)))) * StagePath.bank_shape(side - path.def.half_width)
			wide[r * columns + c] = at

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var places := PackedVector2Array()  # Metres across and along the road.
	var rights := PackedVector2Array()  # Which way right is.
	for r in range(1, rows + 1):
		var here := clampf(start + (r - 1) * STEP, 0.0, path.road_length())
		var sand := path.sand_on_road(here)
		var frozen := 1.0
		if is_winter:  # The same two numbers tell the snowy ground of tarmac and ice.
			sand = path.value_at(path.thaw, here)
			frozen = path.value_at(path.ice, here)
		var heading := path.value_at(path.headings, here)
		for c in columns:
			var i := r * columns + c
			vertices.append(wide[i])
			var across := wide[r * columns + mini(c + 1, columns - 1)] - wide[r * columns + maxi(c - 1, 0)]
			var along := wide[i + columns] - wide[i - columns]
			var normal := across.cross(along).normalized()
			normals.append(normal if normal.y > 0.05 else Vector3.UP)
			colors.append(Color(minf(absf(_offsets[c]) / 32.0, 1.0), 1.0, sand, frozen))
			if is_winter:
				places.append(Vector2(_offsets[c], here))
				rights.append(Vector2(cos(heading), sin(heading)))
	var indices := PackedInt32Array()
	for r in rows - 1:
		for c in columns - 1:
			var near := r * columns + c
			var far := near + columns
			indices.append_array([far, far + 1, near, far + 1, near + 1, near])
	for i in indices:
		piece.faces.append(firm[i] if is_winter else vertices[i])
	piece.arrays.resize(Mesh.ARRAY_MAX)
	piece.arrays[Mesh.ARRAY_VERTEX] = vertices
	piece.arrays[Mesh.ARRAY_NORMAL] = normals
	piece.arrays[Mesh.ARRAY_COLOR] = colors
	if is_winter:
		piece.arrays[Mesh.ARRAY_TEX_UV] = places
		piece.arrays[Mesh.ARRAY_TEX_UV2] = rights
	piece.arrays[Mesh.ARRAY_INDEX] = indices


func _build(piece: Piece) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, piece.arrays)
	piece.mesh = MeshInstance3D.new()
	piece.mesh.mesh = mesh
	piece.mesh.material_override = material
	add_child(piece.mesh)
	piece.arrays = []
	while hurry and piece.solid_parts < SOLID_PARTS:
		_make_solid(piece)


## Preparing the shape of a whole piece takes 10 ms, which can be felt.
func _make_solid(piece: Piece) -> void:
	var triangles := piece.faces.size() / 3
	var from := triangles * piece.solid_parts / SOLID_PARTS * 3
	var to := triangles * (piece.solid_parts + 1) / SOLID_PARTS * 3
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(piece.faces.slice(from, to))
	var collider := CollisionShape3D.new()
	collider.shape = shape
	if not piece.body:
		piece.body = StaticBody3D.new()
		add_child(piece.body)
	piece.body.add_child(collider)
	piece.solid_parts += 1
	if piece.solid_parts == SOLID_PARTS:
		piece.faces = PackedVector3Array()
