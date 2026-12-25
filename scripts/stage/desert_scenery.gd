class_name DesertScenery
extends Forest
## Cacti, yucca trees, bushes and boulders. Streams them the way Forest does,
## with other rules for what stands where.

const STEEP := 0.5  ## Nothing grows on ground that climbs more than this.


## Runs on a worker thread.
func _plan_tile(tile: Tile, key: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, path.def.seed_value))
	for i in BLOCKS * BLOCKS:
		tile.blocks.append([PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()])
		tile.trunks.append([])
	var keep_out := path.def.half_width + 2.4
	var side_count := int(TILE / SPACING)
	var rows: Array[PackedFloat32Array] = []
	for i in side_count * side_count:
		var x := tile.origin.x + (i % side_count + rng.randf()) * SPACING
		var z := tile.origin.y + (floorf(float(i) / side_count) + rng.randf()) * SPACING
		var chance := rng.randf()
		# Groups of plants with bare ground between them.
		var density := 0.005 + 0.060 * smoothstep(0.0, 0.5, _groves.get_noise_2d(x, z))
		if chance > density:
			continue
		if chance > density * (1.0 - 0.94 * path.relief.dunes_at(x, z)):
			continue
		var ground := path.ground(x, z)
		if ground.y < keep_out + 1.2 or _slope(x, z, ground.x) > STEEP:
			continue
		var is_yucca := _species.get_noise_2d(x, z) + rng.randf_range(-0.25, 0.25) > 0.1
		var kind := (2 if is_yucca else 0) + int(rng.randf() < 0.55)
		var size := rng.randf_range(0.62, 1.2)
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x, ground.x - 0.06, z))
		var tint := rng.randf()
		var block := clampi(int((x - tile.origin.x) / BLOCK), 0, BLOCKS - 1) \
				+ clampi(int((z - tile.origin.y) / BLOCK), 0, BLOCKS - 1) * BLOCKS
		_append(tile.blocks[block][kind], at, kind, tint, 0.0)
		var row := PackedFloat32Array()
		_append(row, at, kind, tint, kit.tree_heights[kind])
		rows.append(row)
		tile.trunks[block].append(Vector4(x, ground.x, z, 0.26 * size))
	# There are few enough to draw every one of them, however far away.
	for row in rows:
		tile.pictures.append_array(row)
	tile.count = rows.size()
	_plan_props(tile, rng, keep_out)


## The most the ground climbs or falls per metre, in any direction.
func _slope(x: float, z: float, height: float) -> float:
	var most := 0.0
	for way: Vector2 in [Vector2(2.2, 0), Vector2(-2.2, 0), Vector2(0, 2.2), Vector2(0, -2.2)]:
		most = maxf(most, absf(path.ground(x + way.x, z + way.y).x - height) / 2.2)
	return most


func _plan_props(tile: Tile, rng: RandomNumberGenerator, keep_out: float) -> void:
	for i in 64:
		var spot := tile.origin + Vector2(rng.randf(), rng.randf()) * TILE
		var luck := rng.randf()
		var ground := path.ground(spot.x, spot.y)
		var risen := path.relief.height(spot.x, spot.y, ground.y if ground.y < 31.0 else StagePath.FAR)
		# Rocks lie where they fell, at the foot of the cliffs.
		var fallen := smoothstep(0.3, 2.0, risen) * (1.0 - smoothstep(9.0, 13.0, risen))
		var sandy := path.relief.dunes_at(spot.x, spot.y)
		if luck > (0.10 + 0.75 * fallen) * (1.0 - 0.95 * sandy):
			continue
		var size := (0.22 + 0.5 * rng.randf()) if rng.randf() > 0.12 + 0.4 * fallen else 0.8 + 1.5 * pow(rng.randf(), 2.0)
		if ground.y < keep_out + 0.8 + size * 1.3 or _slope(spot.x, spot.y, ground.x) > 0.7:
			continue
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size),
				Vector3(spot.x, ground.x + size * 0.22, spot.y))
		if size < 0.75:
			_add_prop(tile, "stone_" + "ab"[rng.randi() % 2], at, rng.randf())
		else:
			_add_prop(tile, "boulder_" + "ab"[rng.randi() % 2], at, rng.randf())
		if size > 0.45:
			tile.solids.append(["rock", at])
	if rng.randf() < 0.3:
		var spot := tile.origin + Vector2(rng.randf(), rng.randf()) * TILE
		var ground := path.ground(spot.x, spot.y)
		if ground.y > keep_out + 3.0 and _slope(spot.x, spot.y, ground.x) < 0.2:
			_add_prop(tile, "driftwood", Transform3D(Basis(Vector3.UP, rng.randf() * TAU),
					Vector3(spot.x, ground.x, spot.y)), 0.5)


## Open ground shows boulders from far off.
func _prop_range(mesh: String) -> float:
	return 620.0 if mesh.begins_with("boulder") else 170.0


func _plant_names() -> Array[String]:
	return ["tuft_a", "tuft_b", "sage", "twigs", "scrub", "paddles", "barrel"]


func _choose_plant(rng: RandomNumberGenerator, x: float, z: float, side: float, pick: float) -> String:
	if pick > 0.16:
		return ""
	var sandy := path.relief.dunes_at(x, z)
	var clump := smoothstep(-0.25, 0.35, _groves.get_noise_2d(x * 5.0, z * 5.0))
	var share := (0.02 + 0.14 * clump) * (1.0 - 0.86 * sandy)
	if pick > share:
		return ""
	var ground := path.ground(x, z).x
	if absf(path.ground(x + 1.2, z).x - ground) > 0.75 or absf(path.ground(x, z + 1.2).x - ground) > 0.75:
		return ""
	var choice := rng.randf()
	var room := side - path.def.half_width
	if sandy > 0.5 or choice < 0.70 or room < 1.2:
		return "tuft_a" if choice < 0.42 else "tuft_b"
	if choice < 0.84:
		return "sage"
	if choice < 0.915:
		return "twigs"
	if room < 2.2:
		return "sage"
	return "scrub" if choice < 0.965 else "paddles" if choice < 0.985 else "barrel"
