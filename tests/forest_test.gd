extends Node3D
## Checks tree placement along the stage and that trees stop a car.
## Run: godot --headless --fixed-fps 120 --path . res://tests/forest_test.tscn

var _failures := 0


func _ready() -> void:
	var stage := Stage.new(StageDef.new())
	add_child(stage)
	var forest := stage.forest
	var path := stage.path

	var trees := 0
	var closest := INF
	var closest_prop := INF
	var piles := 0
	var seen := {}
	var step := 400.0
	var distance := path.start_distance()
	while distance < path.finish_distance():
		var at := path.sample(distance)
		var key := Vector2i((Vector2(at.x, at.z) / Forest.TILE).floor())
		distance += step
		if seen.has(key):
			continue
		seen[key] = true
		var tile := _plan(forest, key)
		for block: Array in tile.trunks:
			for trunk: Vector4 in block:
				trees += 1
				closest = minf(closest, path.locate(trunk.x, trunk.z).x)
		for solid: Array in tile.solids:
			closest_prop = minf(closest_prop, path.locate(solid[1].origin.x, solid[1].origin.z).x)
			piles += 1 if solid[0] == "log_pile" else 0
	print("%d big trees in %d roadside tiles, %d log piles" % [trees, seen.size(), piles])
	_check("plenty of trees", trees > seen.size() * 120)
	_check("no trunk on the road (closest %.1f m from centre)" % closest, closest > path.def.half_width + 2.0)
	_check("no rock, stump or log on the road (closest %.1f m)" % closest_prop, closest_prop > path.def.half_width + 2.5)
	var key: Vector2i = seen.keys()[3]
	_check("same stage, same trees", _plan(forest, key).pictures == _plan(forest, key).pictures)

	# Drive a car straight at a tree trunk near the start.
	var from := path.start_distance()
	await stage.load_around(from)
	var viewer := path.sample(from)
	var absent := 0
	var tiles := forest._cells(Vector2(viewer.x, viewer.z), forest.view_distance, Forest.TILE)
	for tile_key in tiles:
		if not forest._tiles.has(tile_key) or forest._tiles[tile_key].node == null:
			absent += 1
	_check("every tree in view is there before the start (%d of %d tiles missing)" % [absent, tiles.size()], absent == 0)
	var ordered := true
	for tile: Forest.Tile in forest._tiles.values():
		if tile.distant:
			var buffer := tile.distant.multimesh.buffer
			for i in tile.count:
				ordered = ordered and absf(buffer[i * 16 + 15] - float(i) / tile.count) < 0.01
			break
	_check("far trees are left out in the order the shader expects", ordered)
	for i in 30:
		stage.stream(viewer)
		await get_tree().physics_frame

	var twice := 0
	var shaded := 0
	for block: Vector2i in forest._cells(Vector2(viewer.x, viewer.z), forest.kit.shade_to, Forest.BLOCK):
		var casters := 0
		for shades: Dictionary in [forest._shade, forest._leafy_shade]:
			if shades.has(block) and shades[block].node.visible:
				casters += 1
				for trees_: MultiMeshInstance3D in shades[block].kinds:
					shaded += 1 if trees_.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY else 0
		twice += 0 if casters == 1 else 1
	_check("every tree nearby casts one shadow (%d blocks wrong)" % twice, twice == 0 and shaded > 20)

	# Undergrowth beside the road reaches further on High and Ultra.
	forest.set_ranges(26.0, 135.0, 58.0, 1300.0, 160.0)
	await stage.load_around(from)
	var bare := 0
	for ahead in range(0, 160, 8):
		var spot := path.sample(from + ahead)
		var block := Vector2i((Vector2(spot.x, spot.z) / Forest.BLOCK).floor())
		bare += 0 if forest._plants.has(block) and forest._plants[block].node else 1
	_check("roadside grass is there 160 m ahead before the start (%d gaps)" % bare, bare == 0)
	var wrong := 0
	var far_plants := 0
	for plants: Forest.Plants in forest._plants.values():
		for mesh: String in plants.drawn:
			var rows: PackedFloat32Array = plants.drawn[mesh].buffer
			for reach in Forest.REACHES + 1:
				var count: int = plants.counts[mesh][reach]
				# The last one counted reaches this step, the next one does not.
				if count > 0 and roundi(rows[count * 16 - 1] * Forest.REACHES) < reach:
					wrong += 1
				if count < rows.size() / 16 and roundi(rows[count * 16 + 15] * Forest.REACHES) >= reach:
					wrong += 1
			far_plants += plants.counts[mesh][Forest.REACHES / 2]
	_check("no grass is left out while it can be seen (%d wrong, %d far plants)" % [wrong, far_plants], wrong == 0 and far_plants > 200)

	# Fly along the road at 200 km/h, 60 frames a second.
	forest.set_ranges(10.0, 60.0, 34.0, 900.0)
	for i in 60:
		stage.stream(viewer)
	var gaps := 0
	var left_out := 0
	var sent := 0
	var held := 0
	for i in 600:
		var spot := path.sample(from + i * 0.93)
		stage.stream(spot)
		await get_tree().process_frame
		for level: Array in [[forest._near, 10.0], [forest._mid, 60.0]]:
			for block in forest._cells(Vector2(spot.x, spot.z), level[1], Forest.BLOCK):
				gaps += 0 if level[0].has(block) else 1
		if i % 7 == 0:
			for level: Array in [[forest._near, 0.0, 10.0], [forest._mid, forest.kit.mid_from, 60.0]]:
				var count := _count_picks(level[0], spot, level[1], level[2])
				left_out += count.x
				sent += count.y
				held += count.z
	_check("3D trees are always ready before the swap (%d late)" % gaps, gaps == 0)
	_check("no tree in view is left out at 200 km/h (%d missing)" % left_out, left_out == 0)
	_check("only part of the trees are sent (%d of %d)" % [sent, held], sent > 1000 and sent < held * 0.8)
	await stage.load_around(from)
	for i in 60:
		stage.stream(viewer)

	var target := Vector4.ZERO
	var best := INF
	for tile: Forest.Tile in forest._tiles.values():
		if tile.node == null:
			continue
		for block: Array in tile.trunks:
			for trunk: Vector4 in block:
				var gap := Vector2(trunk.x - viewer.x, trunk.z - viewer.z).length()
				if gap < best:
					best = gap
					target = trunk
	var tree := Vector3(target.x, 0, target.z)
	var place := path.locate(tree.x, tree.z)
	var start := path.sample(place.y * StagePath.SPACING)
	var toward := (tree - Vector3(start.x, 0, start.z)).normalized()
	var car := Car.new()
	add_child(car)
	car.gearbox.set_mode(Gearbox.Mode.SEQUENTIAL)
	car.place(Transform3D(Basis.looking_at(toward, Vector3.UP), start - toward * 2.0 + Vector3.UP * 0.4))
	car.linear_velocity = toward * 14.0
	for wheel in car.wheels:
		wheel.spin = 14.0 / car.spec.wheel_radius
	var hardest := 0.0
	var last := 14.0
	for i in 180:
		stage.stream(viewer)
		await get_tree().physics_frame
		var speed := car.linear_velocity.length()
		hardest = maxf(hardest, last - speed)
		last = speed
	_check("hitting a tree stops the car (lost %.1f m/s in one step)" % hardest, hardest > 4.0)
	_check("car does not pass through (%.1f m short)" % (Vector2(car.global_position.x, car.global_position.z)
			.distance_to(Vector2(tree.x, tree.z))),
			(car.global_position - Vector3(start.x, car.global_position.y, start.z)).dot(toward) < place.x + 0.5)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Trees between two distances that are not sent, all sent and all held.
func _count_picks(blocks: Dictionary, viewer: Vector3, from: float, to: float) -> Vector3i:
	var count := Vector3i.ZERO
	for block: Forest.Block in blocks.values():
		for kind in block.kinds.size():
			var rows := block.rows[kind]
			count.y += block.picked[kind].size()
			count.z += rows.size() / 16
			for i in rows.size() / 16:
				var away := Vector2(rows[i * 16 + 3] - viewer.x, rows[i * 16 + 11] - viewer.z).length()
				if away >= from and away <= to and not block.picked[kind].has(i):
					count.x += 1
	return count


func _plan(forest: Forest, key: Vector2i) -> Forest.Tile:
	var tile := Forest.Tile.new()
	tile.origin = Vector2(key) * Forest.TILE
	forest._plan_tile(tile, key)
	return tile


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
