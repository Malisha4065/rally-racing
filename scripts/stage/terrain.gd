class_name Terrain
extends Node3D
## Streams a quadtree of terrain tiles around the viewer. Tiles are computed on
## worker threads and swapped in when a whole set of replacements is ready.

const GRID := 64  ## Quads along each side of a tile.
const LEAF := 128.0  ## Smallest tile, giving 2 m quads.
const ROOT := 2048.0
const MAX_JOBS := 4
const LOADING_JOBS := 16
const UPLOADS_PER_FRAME := 1
const LOOK_EVERY := 3  ## Frames between looks at which tiles are wanted.
## Terrain is pushed down under the road mesh, which covers it.
const SUNK_WITHIN := 7.5
const SUNK_BY := 0.7

class Tile:
	var key: Vector3i
	var origin := Vector2.ZERO
	var size := 0.0
	var arrays := []
	var heights := PackedFloat32Array()
	var done := false  ## Written by the worker as its last action.
	var task := -1
	var mesh: MeshInstance3D
	var body: StaticBody3D

var path: StagePath
var material: Material
var hurry := false  ## While loading: ignore the per-frame limits.
var view_distance := 3000.0
var split := 1.0  ## Split tiles closer than this many tile widths.

var _tiles := {}
var _wanted := {}
var _indices := PackedInt32Array()
var _running := 0
var _turn := 0
var _bodies_due: Array[Tile] = []


func _init(stage_path: StagePath, ground: Material) -> void:
	path = stage_path
	material = ground
	var row := GRID + 3
	for z in GRID + 2:
		for x in GRID + 2:
			var i := z * row + x
			_indices.append_array([i, i + 1, i + row, i + 1, i + row + 1, i + row])


func _exit_tree() -> void:
	for tile: Tile in _tiles.values():
		if tile.task >= 0:
			WorkerThreadPool.wait_for_task_completion(tile.task)


## Updates the wanted tiles for a viewer position. Call every frame.
func stream(viewer: Vector3) -> void:
	# Making the ground solid takes as long as making it visible, so each gets
	# a frame of its own.
	if _bodies_due.is_empty() or hurry:
		_collect_finished()
	while not _bodies_due.is_empty():
		_make_solid(_bodies_due.pop_front())
		if not hurry:
			break
	_turn = (_turn + 1) % LOOK_EVERY
	if _turn != 0 and not hurry:
		return
	_wanted.clear()
	var at := Vector2(viewer.x, viewer.z)
	var first := Vector2i(((at - Vector2.ONE * view_distance) / ROOT).floor())
	var last := Vector2i(((at + Vector2.ONE * view_distance) / ROOT).floor())
	for x in range(first.x, last.x + 1):
		for z in range(first.y, last.y + 1):
			_visit(Vector2(x, z) * ROOT, ROOT, at)
	_start_jobs(at)
	_show_and_free()


## True once full-detail ground, with collision, exists at a position.
func is_ready_at(position_: Vector3) -> bool:
	var cell := (Vector2(position_.x, position_.z) / LEAF).floor()
	var tile: Tile = _tiles.get(Vector3i(int(cell.x), int(cell.y), int(LEAF)))
	return tile != null and tile.body != null


func is_settled() -> bool:
	for key: Vector3i in _wanted:
		if not _tiles.has(key) or _tiles[key].mesh == null:
			return false
	return true


func tile_count() -> int:
	return _tiles.size()


## Returns true if this area can be drawn now from tiles that are loaded.
func _visit(origin: Vector2, size: float, at: Vector2) -> bool:
	var nearest := at.clamp(origin, origin + Vector2.ONE * size)
	var distance := at.distance_to(nearest)
	if distance > view_distance:
		return true
	var key := Vector3i(roundi(origin.x / size), roundi(origin.y / size), int(size))
	var tile: Tile = _tiles.get(key)
	if size > LEAF and distance < size * split:
		var half := size * 0.5
		var ready := true
		var before := _wanted.keys()
		for corner: Vector2 in [Vector2.ZERO, Vector2(half, 0), Vector2(0, half), Vector2(half, half)]:
			ready = _visit(origin + corner, half, at) and ready
		if ready:
			return true
		if tile and tile.mesh:
			# Keep showing the coarse tile until all its replacements exist.
			for child: Vector3i in _wanted.keys():
				if not before.has(child):
					_wanted[child] = false
			_wanted[key] = true
			return true
		return false
	_wanted[key] = true
	return tile != null and tile.mesh != null


func _start_jobs(at: Vector2) -> void:
	if _running >= (LOADING_JOBS if hurry else MAX_JOBS):
		return
	var missing: Array[Vector3i] = []
	for key: Vector3i in _wanted:
		if not _tiles.has(key):
			missing.append(key)
	missing.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return _centre(a).distance_squared_to(at) < _centre(b).distance_squared_to(at))
	for key in missing:
		if _running >= (LOADING_JOBS if hurry else MAX_JOBS):
			return
		var tile := Tile.new()
		tile.key = key
		tile.size = key.z
		tile.origin = Vector2(key.x, key.y) * tile.size
		_tiles[key] = tile
		_running += 1
		tile.task = WorkerThreadPool.add_task(_compute.bind(tile))


func _centre(key: Vector3i) -> Vector2:
	return (Vector2(key.x, key.y) + Vector2(0.5, 0.5)) * key.z


## Runs on a worker thread.
func _compute(tile: Tile) -> void:
	var row := GRID + 3
	var step := tile.size / GRID
	var raw := PackedFloat32Array()
	var sides := PackedFloat32Array()
	raw.resize(row * row)
	sides.resize(row * row)
	var sink_reach := SUNK_WITHIN + maxf(step - 2.0, 0.0) * 0.5
	for z in row:
		for x in row:
			var i := z * row + x
			var ground := path.ground(tile.origin.x + (x - 1) * step, tile.origin.y + (z - 1) * step)
			raw[i] = ground.x
			sides[i] = ground.y
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(row * row)
	normals.resize(row * row)
	colors.resize(row * row)
	var sandy := not path.sand.is_empty()
	for z in row:
		for x in row:
			# The outer ring folds down into a skirt that hides seams.
			var cx := clampi(x, 1, GRID + 1)
			var cz := clampi(z, 1, GRID + 1)
			var i := z * row + x
			var c := cz * row + cx
			var height := raw[c]
			if sides[c] < sink_reach:
				height -= SUNK_BY
			if x != cx or z != cz:
				height -= step * 0.6 + 0.3
			vertices[i] = Vector3((cx - 1) * step, height, (cz - 1) * step)
			normals[i] = Vector3(raw[c - 1] - raw[c + 1], step * 2.0, raw[c - row] - raw[c + row]).normalized()
			colors[i] = Color(minf(sides[c] / 32.0, 1.0), 0.0, 0.0)
			if sandy and sides[c] < 10.0:
				var place := path.locate(tile.origin.x + (cx - 1) * step, tile.origin.y + (cz - 1) * step)
				colors[i].b = path.sand_on_road(place.y * StagePath.SPACING)
	if tile.size == LEAF:
		tile.heights.resize((GRID + 1) * (GRID + 1))
		for z in GRID + 1:
			for x in GRID + 1:
				tile.heights[z * (GRID + 1) + x] = vertices[(z + 1) * row + x + 1].y / step
	tile.arrays.resize(Mesh.ARRAY_MAX)
	tile.arrays[Mesh.ARRAY_VERTEX] = vertices
	tile.arrays[Mesh.ARRAY_NORMAL] = normals
	tile.arrays[Mesh.ARRAY_COLOR] = colors
	tile.arrays[Mesh.ARRAY_INDEX] = _indices
	tile.done = true


func _collect_finished() -> void:
	var uploads := 0
	for tile: Tile in _tiles.values():
		if tile.task < 0 or (uploads >= UPLOADS_PER_FRAME and not hurry):
			continue
		if not WorkerThreadPool.is_task_completed(tile.task):
			continue
		WorkerThreadPool.wait_for_task_completion(tile.task)
		tile.task = -1
		_running -= 1
		uploads += 1
		_build(tile)


func _build(tile: Tile) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tile.arrays)
	tile.arrays = []
	tile.mesh = MeshInstance3D.new()
	tile.mesh.mesh = mesh
	tile.mesh.material_override = material
	tile.mesh.position = Vector3(tile.origin.x, 0.0, tile.origin.y)
	tile.mesh.visible = false
	if tile.size > (1024.0 if path.mountain else 512.0):  # A low sun casts far.
		tile.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tile.mesh)
	if not tile.heights.is_empty():
		_bodies_due.append(tile)


func _make_solid(tile: Tile) -> void:
	if _tiles.get(tile.key) != tile:
		return  # Already gone again.
	var shape := HeightMapShape3D.new()
	shape.map_width = GRID + 1
	shape.map_depth = GRID + 1
	shape.map_data = tile.heights
	tile.heights = PackedFloat32Array()
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3.ONE * (tile.size / GRID)
	tile.body = StaticBody3D.new()
	tile.body.position = tile.mesh.position + Vector3(tile.size, 0.0, tile.size) * 0.5
	tile.body.add_child(collider)
	add_child(tile.body)


func _show_and_free() -> void:
	for key: Vector3i in _tiles.keys():
		var tile: Tile = _tiles[key]
		if tile.task >= 0:
			continue
		if _wanted.has(key):
			tile.mesh.visible = _wanted[key]
		else:
			tile.mesh.queue_free()
			if tile.body:
				tile.body.queue_free()
			_tiles.erase(key)
