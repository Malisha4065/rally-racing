class_name Forest
extends Node3D
## Streams trees, undergrowth, rocks and logs around the viewer.
## Every tree has an exact spot that all levels of detail and the collision
## share. Placement runs on worker threads.

const TILE := 128.0
const BLOCK := 32.0  ## Trees are grouped into 4 x 4 blocks per tile.
const BLOCKS := 4
const SPACING := 4.4  ## Average gap between trees.
const THIN_FROM := 550.0  ## Beyond this only part of the trees are drawn.
const AHEAD_OF_VIEW := 60.0  ## Trees load this much before they can be seen.
## 3D trees are built this much before they show. Little for the detailed ones,
## as the graphics chip has to work on them even while they are hidden.
const NEAR_AHEAD := 6.0
const MID_AHEAD := 9.0
const SOLID_WITHIN := 80.0
## Blocks only send the trees that can be seen, and pick again as the viewer
## moves. Trees this close to being seen are sent as well.
const PICK_MARGIN := 8.0
const PICK_AFTER := 2.0  ## Metres to move before picking again,
const PICK_LATE := 4.0  ## and before a block goes ahead of the others.
const PICKS_PER_FRAME := 10
const LEAFY_SHADE := 24.0  ## Trees this close cast shadows with every branch in them.
const PLANT_SPACING := 0.62
const ROADSIDE := 16.0  ## Undergrowth this close to the road can be seen from afar.
const REACHES := 16  ## Different distances at which roadside plants end.
const MAX_JOBS := 3
const LOADING_JOBS := 16
const BUILDS_PER_FRAME := 2
const TRUNK_LAYER := 2

class Tile:
	var origin := Vector2.ZERO
	var pictures := PackedFloat32Array()
	var count := 0
	var blocks: Array = []  ## Per block: one buffer per kind of tree.
	var trunks: Array = []  ## Per block: Vector4(position, radius).
	var props := {}  ## Mesh name -> buffer.
	var solids: Array = []  ## [shape kind, Transform3D]
	var task := -1
	var node: Node3D
	var distant: MultiMeshInstance3D

class Plants:
	var origin := Vector2.ZERO
	var buffers := {}
	var counts := {}  ## Mesh name -> how many plants reach at least each step.
	var drawn := {}  ## Mesh name -> MultiMesh.
	var task := -1
	var node: Node3D

## The trees of one block in one level of detail.
class Block:
	var node := Node3D.new()
	var origin := Vector2.ZERO
	var kinds: Array[MultiMeshInstance3D] = []
	var rows: Array[PackedFloat32Array] = []  ## All trees, per kind.
	var picked: Array[PackedInt32Array] = []  ## The ones that are sent.
	var picked_at := Vector2.INF
	var is_whole := true

	func pick(at: Vector2, from: float, to: float) -> void:
		picked_at = at
		is_whole = true
		var low := maxf(from, 0.0) ** 2
		var high := to * to
		for kind in kinds.size():
			var all := rows[kind]
			var chosen := PackedInt32Array()
			for i in all.size() / 16:
				var away := at.distance_squared_to(Vector2(all[i * 16 + 3], all[i * 16 + 11]))
				if away >= low and away <= high:
					chosen.append(i)
			is_whole = is_whole and chosen.size() == all.size() / 16
			if chosen == picked[kind]:
				continue
			picked[kind] = chosen
			var sent := PackedFloat32Array()
			for i in chosen:
				sent.append_array(all.slice(i * 16, i * 16 + 16))
			sent.resize(all.size())
			kinds[kind].multimesh.buffer = sent
			kinds[kind].multimesh.visible_instance_count = chosen.size()
			kinds[kind].visible = not chosen.is_empty()

var path: StagePath
var kit: ForestKit
var hurry := false  ## While loading: ignore the per-frame limits.
var view_distance := 1300.0

var _tiles := {}
var _plants := {}
var _beside_road := {}  ## Block -> true when roadside plants can grow in it.
var _near := {}  ## Block position -> Block with full-detail trees.
var _mid := {}
var _shade := {}  ## Block position -> Block that only casts shadows, from plain shapes.
var _leafy_shade := {}  ## The same from real branches, for blocks nearby.
var _bodies := {}  ## Block -> physics body.
var _shapes := {}
var _jobs: Array[RefCounted] = []  ## Tiles and plants that are still being planned.
var _turn := 0
var _groves := FastNoiseLite.new()
var _species := FastNoiseLite.new()


func _init(stage_path: StagePath) -> void:
	path = stage_path
	kit = ForestKit.new(path.def.biome)
	_groves.seed = path.def.seed_value + 20
	_groves.frequency = 1.0 / 130.0
	_species.seed = path.def.seed_value + 21
	_species.frequency = 1.0 / 320.0


func _exit_tree() -> void:
	for job: RefCounted in _tiles.values() + _plants.values():
		if job.task >= 0:
			WorkerThreadPool.wait_for_task_completion(job.task)
	for body: RID in _bodies.values():
		PhysicsServer3D.free_rid(body)
	_bodies.clear()


## Loads what is needed around a viewer position. Call every frame.
func stream(viewer: Vector3) -> void:
	kit.set_viewer(viewer)
	var at := Vector2(viewer.x, viewer.z)
	_finish_jobs()
	# One kind of upkeep per frame. Together they took 3 ms of every frame, and
	# now and then 10. A fast car moves about 3 m in a full round.
	_turn = (_turn + 1) % 4
	if _turn == 0 or hurry:
		_stream_plants(at)
	if _turn == 1 or hurry:
		_stream_tiles(at)
	if _turn == 2 or hurry:
		_stream_blocks(_near, at, kit.near_to, NEAR_AHEAD, "_near")
		_stream_blocks(_mid, at, kit.mid_to, MID_AHEAD, "_mid")
		_stream_shade(at)
	if _turn == 3 or hurry:
		_stream_solids(at)
	# Twice a round: once is too late for some trees at 200 km/h.
	if _turn % 2 == 1 or hurry:
		_pick(_near, at, 0.0, kit.near_to)
		_pick(_mid, at, kit.mid_from, kit.mid_to)


func set_ranges(near: float, mid: float, plants: float, trees: float, roadside := 0.0, shade := INF) -> void:
	kit.set_ranges(near, mid, plants, trees, roadside, shade)
	view_distance = trees
	for block: Block in _near.values() + _mid.values():
		block.picked_at = Vector2.INF


func is_ready_near(viewer: Vector3) -> bool:
	var at := Vector2(viewer.x, viewer.z)
	for key: Vector2i in _cells(at, view_distance, TILE):
		if not _tiles.has(key) or _tiles[key].node == null:
			return false
	for key: Vector2i in _plant_cells(at, 0.0):
		if not _plants.has(key) or _plants[key].node == null:
			return false
	return true


func _cells(at: Vector2, reach: float, size: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	# Also the cells that only touch the edge of the reach, as _gap counts them in.
	var low := Vector2i(((at - Vector2.ONE * reach) / size).ceil()) - Vector2i.ONE
	var high := Vector2i(((at + Vector2.ONE * reach) / size).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			if _gap(at, Vector2(x, y) * size, size) <= reach:
				result.append(Vector2i(x, y))
	return result


func _gap(at: Vector2, origin: Vector2, size: float) -> float:
	return at.distance_to(at.clamp(origin, origin + Vector2.ONE * size))


# --- Trees --------------------------------------------------------------------

func _stream_tiles(at: Vector2) -> void:
	for key: Vector2i in _tiles.keys():
		var tile: Tile = _tiles[key]
		if tile.task >= 0:
			continue
		var gap := _gap(at, tile.origin, TILE)
		if gap > view_distance + TILE:
			tile.node.queue_free()
			_tiles.erase(key)
			continue
		# Skips trees the shader hides anyway. Buffers are in random order, so
		# drawing fewer thins evenly.
		var shown := ceili(tile.count * shown_share(gap))
		if tile.distant and tile.distant.multimesh.visible_instance_count != shown:
			tile.distant.multimesh.visible_instance_count = shown
	if _jobs.size() >= (LOADING_JOBS if hurry else MAX_JOBS):
		return
	var missing := _cells(at, view_distance + AHEAD_OF_VIEW, TILE).filter(func(k: Vector2i) -> bool: return not _tiles.has(k))
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _gap(at, Vector2(a) * TILE, TILE) < _gap(at, Vector2(b) * TILE, TILE))
	for key: Vector2i in missing:
		if _jobs.size() >= (LOADING_JOBS if hurry else MAX_JOBS):
			return
		var tile := Tile.new()
		tile.origin = Vector2(key) * TILE
		_tiles[key] = tile
		_jobs.append(tile)
		tile.task = WorkerThreadPool.add_task(_plan_tile.bind(tile, key))


## Part of the trees drawn at a distance. Same rule as in impostor.gdshader.
static func shown_share(away: float) -> float:
	return clampf(1.0 - (away - THIN_FROM) / 900.0, 0.4, 1.0)


## Runs on a worker thread.
func _plan_tile(tile: Tile, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, path.def.seed_value))
	for i in BLOCKS * BLOCKS:
		tile.blocks.append([PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()])
		tile.trunks.append([])
	var keep_out := path.def.half_width + 2.4
	var side_count := int(TILE / SPACING)
	var pictures: Array[PackedFloat32Array] = []
	for i in side_count * side_count:
		var x := tile.origin.x + (i % side_count + rng.randf()) * SPACING
		var z := tile.origin.y + (floorf(float(i) / side_count) + rng.randf()) * SPACING
		var chance := rng.randf()
		var grove := _groves.get_noise_2d(x, z)
		var ground := path.ground(x, z)
		var side := ground.y
		if side < keep_out:
			continue
		var density := smoothstep(-0.42, -0.16, grove) * 0.86 + 0.04
		var saplings := 0.14
		if path.mountain:
			var share := path.mountain.woods(x, z, ground.x) * path.plan.woods(x, z, path.locate(x, z))
			density *= share
			saplings *= share
		density *= lerpf(0.45, 1.0, smoothstep(keep_out, keep_out + 6.0, side))
		var small := rng.randf() < (0.4 if side < keep_out + 5.0 or density < 0.4 else 0.12)
		if chance > density + (saplings if small else 0.0):
			continue
		var is_pine := _species.get_noise_2d(x, z) + rng.randf_range(-0.35, 0.35) > 0.12
		var kind := (2 if is_pine and not small else 0) + rng.randi() % 2
		var size := rng.randf_range(0.2, 0.5) if small else rng.randf_range(0.78, 1.18)
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x, ground.x - 0.08, z))
		var tint := rng.randf()
		var block := clampi(int((x - tile.origin.x) / BLOCK), 0, BLOCKS - 1) \
				+ clampi(int((z - tile.origin.y) / BLOCK), 0, BLOCKS - 1) * BLOCKS
		_append(tile.blocks[block][kind], at, kind, tint, 0.0)
		var picture := PackedFloat32Array()
		_append(picture, at, kind, tint, kit.tree_heights[kind])
		pictures.append(picture)
		if not small:
			tile.trunks[block].append(Vector4(x, ground.x, z, 0.2 * size))
	for i in range(pictures.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := pictures[i]
		pictures[i] = pictures[j]
		pictures[j] = swap
	for i in pictures.size():
		var picture := pictures[i]
		picture[15] = float(i) / pictures.size()  # Decides which are left out far away.
		tile.pictures.append_array(picture)
	tile.count = pictures.size()
	_plan_props(tile, rng, keep_out)


func _plan_props(tile: Tile, rng: RandomNumberGenerator, keep_out: float) -> void:
	for i in 22:
		var spot := tile.origin + Vector2(rng.randf(), rng.randf()) * TILE
		var ground := path.ground(spot.x, spot.y)
		if ground.y < keep_out + 0.8:
			continue
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(spot.x, ground.x, spot.y))
		if i < 14:
			var size := 0.25 + 1.1 * pow(rng.randf(), 2.5)
			at.basis = at.basis.scaled(Vector3.ONE * size)
			at.origin.y += size * 0.12
			_add_prop(tile, "rock_" + "abc"[rng.randi() % 3], at, rng.randf())
			if size > 0.45:
				tile.solids.append(["rock", at])
		else:
			_add_prop(tile, "stump", at, rng.randf())
			tile.solids.append(["stump", at])
	# Now and then, a stack of felled logs beside the road.
	for attempt in 40:
		var spot := tile.origin + Vector2(rng.randf(), rng.randf()) * TILE
		var place := path.locate(spot.x, spot.y)
		if place.x < keep_out + 2.6 or place.x > keep_out + 4.5:
			continue
		if rng.randf() < 0.3:
			var heading := path.value_at(path.headings, place.y * StagePath.SPACING)
			var at := Transform3D(Basis(Vector3.UP, PI / 2 - heading),
					Vector3(spot.x, path.ground(spot.x, spot.y).x - 0.1, spot.y))
			_add_prop(tile, "log_pile", at, 0.5)
			tile.solids.append(["log_pile", at])
		break


func _add_prop(tile: Tile, mesh: String, at: Transform3D, tint: float) -> void:
	var buffer: PackedFloat32Array = tile.props.get(mesh, PackedFloat32Array())
	_append(buffer, at, 0, tint, 0.0)
	tile.props[mesh] = buffer


## Adds one instance in the layout MultiMesh.buffer expects.
static func _append(buffer: PackedFloat32Array, at: Transform3D, kind: int, tint: float, height: float) -> void:
	var b := at.basis
	var o := at.origin
	buffer.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y,
			b.x.z, b.y.z, b.z.z, o.z, kind, tint, height, 0.0])


func _finish_jobs() -> void:
	var built := 0
	for i in range(_jobs.size() - 1, -1, -1):
		var job := _jobs[i]
		if built >= BUILDS_PER_FRAME and not hurry:
			return
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_jobs.remove_at(i)
		job.task = -1
		built += 1
		job.node = Node3D.new()
		add_child(job.node)
		if job is Tile:
			_build_tile(job)
		else:
			for mesh: String in job.buffers:
				job.drawn[mesh] = _draw(job.node, kit.meshes[mesh], job.buffers[mesh], false).multimesh
			job.buffers = {}


func _build_tile(tile: Tile) -> void:
	if tile.count > 0:
		tile.distant = _draw(tile.node, kit.impostor, tile.pictures, false)
		tile.pictures = PackedFloat32Array()
	for mesh: String in tile.props:
		_draw(tile.node, kit.meshes[mesh], tile.props[mesh], true).visibility_range_end = _prop_range(mesh)
	tile.props = {}


## Metres from which a kind of rock or log is drawn.
func _prop_range(_mesh: String) -> float:
	return 230.0


func _draw(parent: Node3D, mesh: Mesh, buffer: PackedFloat32Array, shadows: bool) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = buffer.size() / 16
	many.buffer = buffer
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


## Tile and index of a block, or null if the tile is not loaded.
func _tile_of(block: Vector2i) -> Tile:
	var tile: Tile = _tiles.get(Vector2i((Vector2(block) / BLOCKS).floor()))
	return tile if tile and tile.node else null


func _stream_blocks(shown: Dictionary, at: Vector2, reach: float, ahead: float, suffix: String) -> void:
	for key: Vector2i in shown.keys():
		if _gap(at, Vector2(key) * BLOCK, BLOCK) > reach + ahead + 6.0:
			shown[key].node.queue_free()
			shown.erase(key)
	var built := 0
	for key in _cells(at, reach + ahead, BLOCK):
		if shown.has(key):
			continue
		var tile := _tile_of(key)
		if tile == null:
			continue
		var holder := Block.new()
		holder.origin = Vector2(key) * BLOCK
		add_child(holder.node)
		shown[key] = holder
		var block: Array = tile.blocks[posmod(key.x, BLOCKS) + posmod(key.y, BLOCKS) * BLOCKS]
		for kind in 4:
			if not block[kind].is_empty():
				var trees := _draw(holder.node, kit.meshes[kit.trees[kind] + suffix], block[kind], false)
				# The picked trees change, but where the block is does not.
				trees.multimesh.custom_aabb = trees.multimesh.get_aabb()
				holder.kinds.append(trees)
				holder.rows.append(block[kind])
				holder.picked.append(PackedInt32Array(range(block[kind].size() / 16)))
				if suffix in ["_shade", "_leafy"]:
					trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		built += 1
		if built >= 3 and not hurry:
			return


## Sends each block's trees between two distances only. The rest would be
## hidden by the shader, but only after the graphics card had worked on them.
func _pick(shown: Dictionary, at: Vector2, from: float, to: float) -> void:
	from -= PICK_MARGIN
	to += PICK_MARGIN
	var left := PICKS_PER_FRAME
	for overdue: float in [PICK_LATE, PICK_AFTER]:
		for block: Block in shown.values():
			if at.distance_to(block.picked_at) < overdue:
				continue
			# Most blocks are well inside the range and never change.
			if block.is_whole and _gap(at, block.origin, BLOCK) >= from and _reach(at, block.origin) <= to:
				continue
			block.pick(at, from, to)
			left -= 1
			if left <= 0 and not hurry:
				return


## Distance to the furthest corner of a block.
static func _reach(at: Vector2, origin: Vector2) -> float:
	var half := Vector2.ONE * BLOCK / 2.0
	return ((at - origin - half).abs() + half).length()


## Trees cast shadows through stand-ins: real branches close by, where their
## pattern shows on the road, and light shapes beyond.
func _stream_shade(at: Vector2) -> void:
	_stream_blocks(_shade, at, kit.shade_to, 0.0, "_shade")
	_stream_blocks(_leafy_shade, at, minf(LEAFY_SHADE, kit.shade_to), 0.0, "_leafy")
	for key: Vector2i in _shade:
		_shade[key].node.visible = not _leafy_shade.has(key)


# --- Undergrowth --------------------------------------------------------------

## Blocks that need undergrowth: all close ones, further on only by the road.
func _plant_cells(at: Vector2, margin: float) -> Array[Vector2i]:
	var close := _cells(at, kit.plants_to + margin, BLOCK)
	if kit.roadside_to <= kit.plants_to:
		return close
	for key in _cells(at, kit.roadside_to + margin, BLOCK):
		if _is_beside_road(key) and _gap(at, Vector2(key) * BLOCK, BLOCK) > kit.plants_to + margin:
			close.append(key)
	return close


func _is_beside_road(key: Vector2i) -> bool:
	if not _beside_road.has(key):
		var found := false
		for i in 9:
			var spot := (Vector2(key) + Vector2(i % 3, floorf(i / 3.0)) * 0.5) * BLOCK
			# Every spot in the block is within 11.4 m of one of these nine.
			found = found or path.locate(spot.x, spot.y).x < ROADSIDE + 11.4
		_beside_road[key] = found
	return _beside_road[key]


## The lowest reach, 0 to REACHES, that still shows at a distance.
func _reach_step(gap: float) -> int:
	if gap <= kit.plants_to or kit.roadside_to <= kit.plants_to:
		return 0
	return clampi(ceili((gap - kit.plants_to) / (kit.roadside_to - kit.plants_to) * REACHES), 0, REACHES)


func _stream_plants(at: Vector2) -> void:
	for key: Vector2i in _plants.keys():
		var plants: Plants = _plants[key]
		if plants.task >= 0:
			continue
		var gap := _gap(at, plants.origin, BLOCK)
		if gap > (kit.roadside_to if _is_beside_road(key) else kit.plants_to) + 20.0:
			plants.node.queue_free()
			_plants.erase(key)
			continue
		# Skips plants the shader hides anyway.
		var step := _reach_step(gap)
		for mesh: String in plants.drawn:
			var shown: int = plants.counts[mesh][step]
			if plants.drawn[mesh].visible_instance_count != shown:
				plants.drawn[mesh].visible_instance_count = shown
	for key in _plant_cells(at, 12.0):
		if _jobs.size() >= (LOADING_JOBS if hurry else MAX_JOBS):
			return
		if _plants.has(key):
			continue
		var plants := Plants.new()
		plants.origin = Vector2(key) * BLOCK
		_plants[key] = plants
		_jobs.append(plants)
		plants.task = WorkerThreadPool.add_task(_plan_plants.bind(plants, key))


## Runs on a worker thread.
func _plan_plants(plants: Plants, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, path.def.seed_value + 5))
	var buffers := {}
	for mesh in _plant_names():
		buffers[mesh] = []
		for step in REACHES + 1:
			buffers[mesh].append(PackedFloat32Array())
	var side_count := int(BLOCK / PLANT_SPACING)
	for i in side_count * side_count:
		var x := plants.origin.x + (i % side_count + rng.randf()) * PLANT_SPACING
		var z := plants.origin.y + (floorf(float(i) / side_count) + rng.randf()) * PLANT_SPACING
		var pick := rng.randf()
		var side := path.locate(x, z).x
		if side < path.def.half_width + 0.45:
			continue
		var size := rng.randf_range(0.7, 1.3)
		var mesh := _choose_plant(rng, x, z, side, pick)
		if mesh == "":
			continue
		if mesh.begins_with("grass"):
			size *= lerpf(0.65, 1.1, smoothstep(3.4, 5.5, side))
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size),
				Vector3(x, path.ground(x, z).x - 0.02, z))
		# Beside the road every plant has its own reach, most of them long.
		var step := 0
		if side < ROADSIDE:
			var luck := fposmod(x * 7.13 + z * 3.77, 1.0)
			step = clampi(ceili((1.0 - luck * luck) * REACHES), 1, REACHES)
		var row: PackedFloat32Array = buffers[mesh][step]
		_append(row, at, 0, rng.randf(), 0.0)
		row[-1] = float(step) / REACHES
		buffers[mesh][step] = row
	# Longest reach first, so the rest can be left out far away.
	for mesh: String in buffers:
		var all := PackedFloat32Array()
		var counts := PackedInt32Array()
		counts.resize(REACHES + 1)
		for step in range(REACHES, -1, -1):
			all.append_array(buffers[mesh][step])
			counts[step] = all.size() / 16
		if not all.is_empty():
			plants.buffers[mesh] = all
			plants.counts[mesh] = counts


func _plant_names() -> Array[String]:
	return ["grass_a", "grass_b", "fern", "shrub"]


## What grows at a spot, or "". pick is random, from 0 to 1.
func _choose_plant(rng: RandomNumberGenerator, x: float, z: float, side: float, pick: float) -> String:
	# Grass likes the light beside the road, ferns the shade.
	var light := 1.0 - smoothstep(6.0, 13.0, side)
	var clump := _groves.get_noise_2d(x * 9.0, z * 9.0)
	if pick < 0.10 + 0.62 * light + clump * 0.25:
		return "grass_b" if rng.randf() < 0.22 and side > path.def.half_width + 1.4 else "grass_a"
	if side > path.def.half_width + 1.6 and pick > 0.955 - clump * 0.05:
		return "fern" if clump > 0.0 else "shrub"
	return ""


# --- Collision ----------------------------------------------------------------

func _shape(kind: String, radius := 0.0) -> RID:
	var key := kind if radius == 0.0 else "%s%.2f" % [kind, radius]
	if not _shapes.has(key):
		var shape: Shape3D
		match kind:
			"trunk":
				shape = CylinderShape3D.new()
				shape.radius = radius
				shape.height = 7.0
			"rock":
				shape = SphereShape3D.new()
				shape.radius = radius
			"stump":
				shape = CylinderShape3D.new()
				shape.radius = 0.3
				shape.height = 0.9
			"log_pile":
				shape = BoxShape3D.new()
				shape.size = Vector3(4.9, 1.5, 2.2)
		_shapes[key] = shape
	return _shapes[key].get_rid()


func _stream_solids(at: Vector2) -> void:
	for key: Vector2i in _bodies.keys():
		if _gap(at, Vector2(key) * BLOCK, BLOCK) > SOLID_WITHIN + 20.0:
			PhysicsServer3D.free_rid(_bodies[key])
			_bodies.erase(key)
	for key in _cells(at, SOLID_WITHIN, BLOCK):
		if _bodies.has(key):
			continue
		var tile := _tile_of(key)
		if tile == null:
			continue
		var body := PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_collision_layer(body, TRUNK_LAYER)
		PhysicsServer3D.body_set_collision_mask(body, 0)
		for trunk: Vector4 in tile.trunks[posmod(key.x, BLOCKS) + posmod(key.y, BLOCKS) * BLOCKS]:
			PhysicsServer3D.body_add_shape(body, _shape("trunk", snappedf(trunk.w, 0.04)),
					Transform3D(Basis.IDENTITY, Vector3(trunk.x, trunk.y + 3.0, trunk.z)))
		var area := Rect2(Vector2(key) * BLOCK, Vector2.ONE * BLOCK)
		for solid: Array in tile.solids:
			var where: Transform3D = solid[1]
			if not area.has_point(Vector2(where.origin.x, where.origin.z)):
				continue
			var radius := 0.0
			if solid[0] == "rock":
				radius = snappedf(where.basis.get_scale().x * 0.72, 0.1)
				where.basis = Basis.IDENTITY
			elif solid[0] == "log_pile":
				where.origin.y += 0.75
			PhysicsServer3D.body_add_shape(body, _shape(solid[0], radius), where)
		PhysicsServer3D.body_set_space(body, get_world_3d().space)
		_bodies[key] = body
