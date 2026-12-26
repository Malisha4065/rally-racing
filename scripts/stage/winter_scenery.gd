class_name WinterScenery
extends Forest
## Frosted trees up to the tree line, with bushes, dead grass and icy rocks
## between them, and marker poles all along the road.

const POLE_SPACING := 25.0
const POLE_GROUP := 300.0  ## Metres of road whose poles are drawn together.


func _init(stage_path: StagePath) -> void:
	super(stage_path)
	_place_poles()


func _place_poles() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var buffer := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = path.def.seed_value + 40
	var count := int((path.finish_distance() - path.start_distance()) / POLE_SPACING)
	var poles := 0
	for i in range(1, count):
		var distance := path.start_distance() + i * POLE_SPACING
		var heading := path.value_at(path.headings, distance)
		var centre := path.sample(distance)
		if path.plan.in_gallery(distance, 3.0) > 0.0:
			continue
		for side: int in [-1, 1]:
			var foot := centre + Vector3(cos(heading), 0.0, sin(heading)) * side * (path.def.half_width + rng.randf_range(1.75, 2.05))
			foot.y = path.ground(foot.x, foot.z).x + 0.1
			if path.plan.is_built_on(foot.x, foot.z, 0.5):
				continue
			# Snow and ploughs have pushed most of them a little askew.
			var lean := Basis(Vector3(rng.randfn(0.0, 0.045), 0.0, rng.randfn(0.0, 0.045)).normalized(), absf(rng.randfn(0.0, 0.05)))
			_append(buffer, Transform3D(lean, foot), 0, 0.5, 0.0)
			poles += 1
		if poles > 0 and (poles * POLE_SPACING / 2.0 >= POLE_GROUP or i == count - 1):
			var group := _draw(holder, kit.meshes["pole"], buffer, true)
			group.visibility_range_end = 650.0
			buffer = PackedFloat32Array()
			poles = 0


func _plan_props(tile: Tile, rng: RandomNumberGenerator, keep_out: float) -> void:
	for i in 40:
		var spot := tile.origin + Vector2(rng.randf(), rng.randf()) * TILE
		var luck := rng.randf()
		var ground := path.ground(spot.x, spot.y)
		var slope := _slope(spot.x, spot.y, ground.x)
		# More of them lie under the steep sides.
		if luck > 0.16 + 0.5 * smoothstep(0.25, 0.6, slope):
			continue
		var size := 0.35 + 0.5 * rng.randf() if rng.randf() < 0.75 else 0.9 + 1.7 * pow(rng.randf(), 2.0)
		if ground.y < keep_out + 1.4 + size * 1.3 or slope > 1.0 or not _is_free(spot, size + 1.0):
			continue
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size),
				Vector3(spot.x, ground.x + size * 0.15, spot.y))
		_add_prop(tile, "boulder_" + "abc"[rng.randi() % 3], at, rng.randf())
		if size > 0.45:
			tile.solids.append(["rock", at])
	for i in 6:
		var spot := tile.origin + Vector2(rng.randf(), rng.randf()) * TILE
		var ground := path.ground(spot.x, spot.y)
		if ground.y < keep_out + 1.5 or not _is_free(spot, 1.0) or rng.randf() > path.mountain.woods(spot.x, spot.y, ground.x):
			continue
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(spot.x, ground.x, spot.y))
		_add_prop(tile, "stump", at, rng.randf())
		tile.solids.append(["stump", at])


## False on the lake, in the gallery and where a house stands.
func _is_free(spot: Vector2, room: float) -> bool:
	return not path.plan.is_built_on(spot.x, spot.y, room) \
			and path.plan.woods(spot.x, spot.y, path.locate(spot.x, spot.y)) > 0.0


func _slope(x: float, z: float, height: float) -> float:
	return maxf(absf(path.ground(x + 2.2, z).x - height), absf(path.ground(x, z + 2.2).x - height)) / 2.2


## Open slopes show boulders from far off.
func _prop_range(mesh: String) -> float:
	return 480.0 if mesh.begins_with("boulder") else 170.0


func _plant_names() -> Array[String]:
	return ["twigs", "bush", "straw"]


func _choose_plant(rng: RandomNumberGenerator, x: float, z: float, side: float, pick: float) -> String:
	if pick > 0.05 or side < path.def.half_width + 2.6:
		return ""
	var clump := smoothstep(-0.1, 0.4, _groves.get_noise_2d(x * 5.0, z * 5.0))
	var ground := path.ground(x, z).x
	if pick > (0.004 + 0.046 * clump) * (0.12 + 0.88 * path.mountain.woods(x, z, ground)):
		return ""
	if _slope(x, z, ground) > 0.8 or not _is_free(Vector2(x, z), 0.8):
		return ""
	var choice := rng.randf()
	return "straw" if choice < 0.62 else "twigs" if choice < 0.86 else "bush"
