extends Node3D
## Checks where cacti, bushes and boulders stand, and where cliffs give shade.
## Run: godot --headless --path . res://tests/desert_test.tscn

var _failures := 0


func _ready() -> void:
	var path := StagePath.new(StageDef.find("sunfall_basin"))
	var scenery := DesertScenery.new(path)
	add_child(scenery)
	var edge := path.def.half_width

	var trees := 0
	var closest := INF
	var closest_rock := INF
	var sizes := {}
	var tiles := {}
	var plants := {}
	var nearest_plant := INF
	var on_dunes := 0
	var distance := path.start_distance()
	while distance < path.finish_distance():
		var at := path.sample(distance)
		var spot := Vector2(at.x, at.z)
		distance += 260.0
		var key := Vector2i((spot / Forest.TILE).floor())
		if not tiles.has(key):
			tiles[key] = _plan(scenery, key)
			for block: Array in tiles[key].trunks:
				for trunk: Vector4 in block:
					trees += 1
					closest = minf(closest, path.locate(trunk.x, trunk.z).x)
					on_dunes += 1 if path.relief.dunes_at(trunk.x, trunk.z) > 0.9 else 0
			for solid: Array in tiles[key].solids:
				var size: float = solid[1].basis.get_scale().x
				closest_rock = minf(closest_rock, path.locate(solid[1].origin.x, solid[1].origin.z).x - size)
			for mesh: String in tiles[key].props:
				sizes[mesh] = sizes.get(mesh, 0) + tiles[key].props[mesh].size() / 16
		var bed := Forest.Plants.new()
		var block_key := Vector2i((spot / Forest.BLOCK).floor())
		bed.origin = Vector2(block_key) * Forest.BLOCK
		scenery._plan_plants(bed, block_key)
		for mesh: String in bed.buffers:
			var rows: PackedFloat32Array = bed.buffers[mesh]
			plants[mesh] = plants.get(mesh, 0) + rows.size() / 16
			for i in rows.size() / 16:
				nearest_plant = minf(nearest_plant, path.locate(rows[i * 16 + 3], rows[i * 16 + 11]).x)
	print("%d tiles: %d cacti and yuccas, rocks %s, plants %s" % [tiles.size(), trees, sizes, plants])
	_check("cacti and yuccas are spread thinly", trees > tiles.size() * 5 and trees < tiles.size() * 60)
	_check("few of them stand among the dunes (%d)" % on_dunes, on_dunes < trees * 0.1)
	_check("no trunk on the road (closest %.1f m from centre)" % closest, closest > edge + 2.0)
	_check("no boulder on the road (closest edge %.1f m from centre)" % closest_rock, closest_rock > edge + 1.5)
	_check("no bush on the road (closest %.1f m)" % nearest_plant, nearest_plant > edge)
	_check("every kind of rock and plant is used", sizes.size() == 5 and plants.size() == 7)
	var some: Vector2i = tiles.keys()[2]
	_check("same stage, same scenery", _plan(scenery, some).pictures == tiles[some].pictures)

	var started := Time.get_ticks_msec()
	var sun := DaySky.to_sun(StageDef.Biome.DESERT)
	var shade := SunShade.new(path, sun)
	print("cliff shade took %d ms" % (Time.get_ticks_msec() - started))
	# Compare with walking towards the sun step by step.
	var picture := shade.texture.get_image()
	var agree := 0
	var dark := 0
	var asked := 0
	for i in range(0, path.points.size(), 40):
		for side: float in [-70.0, 70.0]:
			var heading := path.headings[i]
			var x := path.points[i].x + cos(heading) * side
			var z := path.points[i].z + sin(heading) * side
			var pixel := Vector2i(((Vector2(x, z) - shade.area.position) / SunShade.CELL).floor())
			var seen := picture.get_pixelv(pixel).r
			if seen > 0.1 and seen < 0.9:
				continue  # On the soft edge of a shadow.
			var middle := shade.area.position + (Vector2(pixel) + Vector2.ONE * 0.5) * SunShade.CELL
			var height := path.landscape(middle.x, middle.y)
			var hidden := false
			for step in range(1, 45):
				var to := Vector3(middle.x, height, middle.y) + sun * step * 5.0
				hidden = hidden or path.landscape(to.x, to.z) > to.y + 2.0
			asked += 1
			dark += int(hidden)
			agree += int(hidden == (seen < 0.5))
	_check("shade matches the cliffs (%d of %d, %d in shade)" % [agree, asked, dark], agree > asked * 0.88 and dark > asked * 0.05)
	# Loading waits for every block in reach, so each has to be one that gets loaded.
	var start := path.sample(path.start_distance())
	var never := 0
	for preset in Quality.PRESETS:
		scenery.set_ranges(preset.near, preset.mid, preset.plants, preset.trees, preset.roadside)
		for spot: Vector2 in [Vector2(start.x, start.z), Vector2.ZERO, Vector2(70, 70), Vector2(-70, 1286)]:
			var loading := scenery._plant_cells(spot, 12.0)
			for key in scenery._plant_cells(spot, 0.0):
				never += int(not loading.has(key))
	_check("loading ends at every quality (%d blocks never load)" % never, never == 0)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _plan(scenery: Forest, key: Vector2i) -> Forest.Tile:
	var tile := Forest.Tile.new()
	tile.origin = Vector2(key) * Forest.TILE
	scenery._plan_tile(tile, key)
	return tile


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
