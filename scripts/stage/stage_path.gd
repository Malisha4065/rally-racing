class_name StagePath
extends RefCounted
## Builds the road centreline and answers height and distance queries.
## Safe to query from worker threads once built.

## Height of the bumps on a good and on a worn stretch of road, in metres.
const ROUGHNESS := {
	StageDef.Biome.FOREST: Vector2(0.025, 0.044),
	StageDef.Biome.DESERT: Vector2(0.024, 0.044),
	StageDef.Biome.WINTER: Vector2(0.018, 0.034),
}
const SMOOTH := 0.010  ## The same on tarmac and ice.
const SPACING := 2.0
const CELL := 32.0
const CLEARANCE := 48.0  ## Minimum gap between separate parts of the road.
const HAIRPIN_GAP := 24.0
const HAIRPIN_REACH := 220.0
const MAX_ATTEMPTS := 40000
const RUN_OFF := 120.0  ## Road before the start line and after the finish.
const FAR := 1.0e9

## Bend radius in metres for each pacenote grade. 0 is a hairpin.
const GRADE_RADIUS := [12.5, 17.0, 27.0, 42.0, 65.0, 105.0, 170.0]

class Bend:
	var start := 0.0  ## Distance along the road in metres.
	var end := 0.0
	var direction := 1  ## 1 = right, -1 = left
	var grade := 0
	var angle := 0.0  ## Degrees turned.

var def: StageDef
var points := PackedVector3Array()
var headings := PackedFloat32Array()
var curvatures := PackedFloat32Array()  ## 1 / radius, positive = right.
var banks := PackedFloat32Array()
var corners: Array[Bend] = []
var crests := PackedFloat32Array()  ## Distance along the road of each crest.
var washes := PackedFloat32Array()  ## The same for dry riverbeds.
var sand := PackedFloat32Array()  ## 0 = none on the road, 1 = covered.
var canyon := PackedFloat32Array()  ## 1 where rock walls close in.
var dunes := PackedFloat32Array()  ## 1 where dunes reach the road.
var ice := PackedFloat32Array()  ## 1 where a snowy road is frozen over.
var thaw := PackedFloat32Array()  ## 1 where it has melted down to wet tarmac.
var snowbanks := PackedFloat32Array()  ## Height of the snow ploughed to the sides.
var snowfall := PackedFloat32Array()  ## 0 to 1, like the wind.
var wind := PackedFloat32Array()
var ice_patches: Array[Vector2] = []  ## Where each one starts and ends.

var attempts := 0  ## Pieces tried while laying out, for diagnostics.

var _flat := PackedVector2Array()
var _near := {}  ## cell -> indices of road points in it and its neighbours
var _hills := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _rough := FastNoiseLite.new()
var relief: DesertRelief  ## Only on desert stages.
var mountain: MountainRelief  ## Only on winter stages.
var plan: PassPlan  ## The same: its buildings and lake.


func _init(stage: StageDef) -> void:
	def = stage
	_hills.seed = def.seed_value
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 1.0 / def.hill_size
	_hills.fractal_octaves = 5
	_hills.fractal_gain = 0.42
	_detail.seed = def.seed_value + 1
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.frequency = 1.0 / 26.0
	_detail.fractal_octaves = 3
	_rough.seed = def.seed_value + 2
	_rough.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rough.frequency = 1.0 / 5.0
	_rough.fractal_octaves = 2
	_lay_out()
	_centre_on_origin()
	_set_elevation()
	_set_banking()
	if def.reversed:
		_reverse()
	_index_points()
	if def.biome == StageDef.Biome.DESERT:
		relief = DesertRelief.new(def, _flat, canyon, dunes, _wash_lines())
	if mountain:
		plan = PassPlan.new(self)
		_lay_snow_in_gallery()
		plan.build()


func road_length() -> float:
	return (points.size() - 1) * SPACING


func start_distance() -> float:
	return RUN_OFF


func finish_distance() -> float:
	return road_length() - RUN_OFF


# --- Layout -----------------------------------------------------------------

func _lay_out() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = def.seed_value
	var total := int((def.length + RUN_OFF * 2.0) / SPACING)
	var grid := {}
	# Each entry remembers the point count before a piece, for backtracking.
	var history: Array[Vector2i] = []
	_flat = PackedVector2Array([Vector2.ZERO])
	headings = PackedFloat32Array([0.0])
	curvatures = PackedFloat32Array([0.0])
	_append_piece(PackedFloat32Array(_filled(int(RUN_OFF * 1.4 / SPACING), 0.0)), grid)

	var failures := 0
	attempts = 0
	while _flat.size() <= total:
		attempts += 1
		if attempts > MAX_ATTEMPTS:
			push_error("No room for stage seed %d, stopped at %d m" % [def.seed_value, _flat.size() * SPACING])
			break
		var before := _flat.size()
		var corner := Bend.new()
		var piece := _random_piece(rng, headings[-1], corner, _zone_at(before * SPACING))
		if _append_piece(piece, grid):
			history.append(Vector2i(before, corners.size()))
			failures = 0
			if corner.angle > 0.0:
				corner.start = before * SPACING
				corner.end = (_flat.size() - 1) * SPACING
				corners.append(corner)
			continue
		failures += 1
		if failures > 25 and not history.is_empty():
			# Boxed in: undo the last few pieces and try another way out.
			var undo: Vector2i = history[maxi(history.size() - 4, 0)]
			history.resize(maxi(history.size() - 4, 0))
			_truncate(undo.x, grid)
			corners.resize(undo.y)
			failures = 0
	_truncate(total + 1, grid)
	while not corners.is_empty() and corners[-1].end > total * SPACING:
		corners.pop_back()


func _filled(count: int, value: float) -> Array:
	var result := []
	result.resize(count)
	result.fill(value)
	return result


## The stretch at a distance in driving order of the original direction, or null.
func _zone_at(distance: float) -> StageZone:
	var left := distance - RUN_OFF
	for zone in def.zones:
		if left < zone.length:
			return zone
		left -= zone.length
	return def.zones[-1] if not def.zones.is_empty() else null


func _random_piece(rng: RandomNumberGenerator, heading: float, corner: Bend, zone: StageZone) -> PackedFloat32Array:
	if zone and zone.kind == StageZone.Kind.HAIRPINS:
		return _hairpin_piece(rng, heading, corner, zone)
	var piece := PackedFloat32Array()
	if rng.randf() < (zone.straights if zone else 0.36):
		var straight := rng.randf_range(30.0, lerpf(260.0, 110.0, def.twistiness))
		if zone:
			straight = rng.randf_range(zone.straight.x, zone.straight.y)
		return _straight_piece(rng, straight)

	# Fast grades are common on flowing stages, slow ones on technical stages.
	var speed_bias := 1.0 / zone.quickness if zone else lerpf(0.75, 1.7, def.twistiness)
	var grade := 6 - clampi(int(pow(rng.randf(), 1.0 / speed_bias) * 7.0), 0, 6)
	if zone:
		grade = maxi(grade, zone.slowest)
	if grade == 0 and rng.randf() < 0.45:
		grade = 2
	var angle: float
	match grade:
		0: angle = rng.randf_range(135.0, 172.0)
		1, 2: angle = rng.randf_range(50.0, 105.0)
		3, 4: angle = rng.randf_range(30.0, 85.0)
		_: angle = rng.randf_range(16.0, 48.0)
	# Turn back when the road has swung too far from its overall direction.
	var side := 1 if rng.randf() < 0.5 else -1
	if absf(heading + side * deg_to_rad(angle)) > deg_to_rad(zone.swing if zone else 115.0):
		side = -1 if heading > 0.0 else 1

	return _bend_piece(rng, corner, side, grade, angle)


## Almost straight, as real roads are.
func _straight_piece(rng: RandomNumberGenerator, metres: float) -> PackedFloat32Array:
	var piece := PackedFloat32Array()
	var bend := rng.randf_range(-0.0018, 0.0018)
	var count := int(metres / SPACING)
	for i in count:
		piece.append(bend * sin(PI * i / count))
	return piece


## Climbs a slope from side to side. The straights slant, so the gap between
## two of them grows as fast as the difference in height.
func _hairpin_piece(rng: RandomNumberGenerator, heading: float, corner: Bend, zone: StageZone) -> PackedFloat32Array:
	const SLANT := 77.0
	var slant := rad_to_deg(heading)
	var is_slanted := absf(slant) > SLANT - 12.0
	if is_slanted and not corners.is_empty() and corners[-1].end >= (_flat.size() - 1) * SPACING:
		return _straight_piece(rng, rng.randf_range(zone.straight.x, zone.straight.y))
	var side := -1 if slant > 0.0 else 1
	if is_slanted:
		return _bend_piece(rng, corner, side, 0, absf(slant) + SLANT + rng.randf_range(-4.0, 4.0))
	# The way in: turn across the slope first.
	return _bend_piece(rng, corner, -side, 2, SLANT - absf(slant) + rng.randf_range(-4.0, 4.0))


func _bend_piece(rng: RandomNumberGenerator, corner: Bend, side: int, grade: int, angle: float) -> PackedFloat32Array:
	var piece := PackedFloat32Array()
	var radius: float = GRADE_RADIUS[grade] * rng.randf_range(0.93, 1.12)
	var turn := deg_to_rad(angle)
	var ease_length := clampf(radius * 0.35, 6.0, 34.0)
	ease_length = minf(ease_length, turn * radius * 0.8)
	var arc := turn * radius - ease_length
	var total_length := arc + ease_length * 2.0
	var count := maxi(int(round(total_length / SPACING)), 3)
	var sum := 0.0
	for i in count:
		var s := (i + 0.5) * total_length / count
		var k := clampf(minf(s, total_length - s) / ease_length, 0.0, 1.0)
		piece.append(k)
		sum += k * SPACING
	for i in count:
		piece[i] *= side * turn / sum
	corner.direction = side
	corner.grade = grade
	corner.angle = angle
	return piece


func _append_piece(piece: PackedFloat32Array, grid: Dictionary) -> bool:
	var position := _flat[-1]
	var heading := headings[-1]
	var new_points := PackedVector2Array()
	var new_headings := PackedFloat32Array()
	var first := _flat.size()
	for curvature in piece:
		heading += curvature * SPACING
		var middle := heading - curvature * SPACING * 0.5
		position += Vector2(sin(middle), -cos(middle)) * SPACING
		if _is_blocked(position, first + new_points.size(), grid):
			return false
		new_points.append(position)
		new_headings.append(heading)
	for i in new_points.size():
		var cell := Vector2i((new_points[i] / CLEARANCE).floor())
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(first + i)
	_flat.append_array(new_points)
	headings.append_array(new_headings)
	curvatures.append_array(piece)
	return true


func _is_blocked(position: Vector2, index: int, grid: Dictionary) -> bool:
	var cell := Vector2i((position / CLEARANCE).floor())
	# Points this close along the road are the same corner, not a crossing.
	var newest := index - int(CLEARANCE * 1.9 / SPACING)
	# The two legs of a hairpin may run closer than unrelated stretches.
	var unrelated := index - int(HAIRPIN_REACH / SPACING)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for other: int in grid.get(cell + Vector2i(x, y), []):
				if other >= newest:
					continue
				var gap := CLEARANCE if other < unrelated else HAIRPIN_GAP
				if _flat[other].distance_squared_to(position) < gap * gap:
					return true
	return false


func _truncate(count: int, grid: Dictionary) -> void:
	for i in range(count, _flat.size()):
		grid[Vector2i((_flat[i] / CLEARANCE).floor())].erase(i)
	_flat.resize(count)
	headings.resize(count)
	curvatures.resize(count)


## Keeps coordinates small so distant parts of the stage stay precise.
func _centre_on_origin() -> void:
	var bounds := Rect2(_flat[0], Vector2.ZERO)
	for point in _flat:
		bounds = bounds.expand(point)
	var centre := bounds.get_center().round()
	for i in _flat.size():
		_flat[i] -= centre


# --- Elevation --------------------------------------------------------------

func _set_elevation() -> void:
	var count := _flat.size()
	var heights := PackedFloat32Array()
	if def.biome == StageDef.Biome.WINTER:
		heights = _mountain_heights()
	else:
		for point in _flat:
			heights.append(natural_height(point.x, point.y))
	for _pass in 3:
		heights = _smoothed(heights, int(44.0 / SPACING))
	var step := def.max_gradient * SPACING
	for i in range(1, count):
		heights[i] = clampf(heights[i], heights[i - 1] - step, heights[i - 1] + step)
	heights = _smoothed(heights, int(24.0 / SPACING))

	# Crests: short rises, sharp enough to go light or jump at speed.
	var rng := RandomNumberGenerator.new()
	rng.seed = def.seed_value + 7
	var at := RUN_OFF + 260.0
	while at < finish_distance_for(count) - 150.0:
		var centre := int(at / SPACING)
		if absf(curvatures[centre]) < 0.012:
			var rise := rng.randf_range(0.7, 1.7)
			var width := rng.randf_range(10.0, 17.0) * (_zone_at(at).crest_width if not def.zones.is_empty() else 1.0)
			var reach := int(width * 4.0 / SPACING)
			for i in range(maxi(centre - reach, 0), mini(centre + reach, count)):
				var x := (i - centre) * SPACING / width
				heights[i] += rise * exp(-0.5 * x * x)
			crests.append(at)
		var zone := _zone_at(at)
		at += (zone.crest_spacing if zone else def.crest_spacing) * rng.randf_range(0.5, 1.5)
	if not def.zones.is_empty():
		_shape_zones(heights)

	points.resize(count)
	for i in count:
		points[i] = Vector3(_flat[i].x, heights[i], _flat[i].y)
	if def.biome == StageDef.Biome.WINTER:
		mountain = MountainRelief.new(def, points, _zone_at)
		_lay_snow()


## Decides where the snowy road is icy, where it has thawed, and how high the
## snow lies beside it.
func _lay_snow() -> void:
	var count := points.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = def.seed_value + 11
	ice.resize(count)
	thaw.resize(count)
	snowbanks.resize(count)
	snowfall.resize(count)
	wind.resize(count)
	for i in count:
		snowfall[i] = _zone_at(i * SPACING).snowfall
		wind[i] = _zone_at(i * SPACING).wind
		snowbanks[i] = _zone_at(i * SPACING).banks
	var at := RUN_OFF + 80.0
	while at < finish_distance_for(count) - 80.0:
		var stretch := rng.randf_range(110.0, 260.0)
		if rng.randf() < _zone_at(at).thaw and _zone_at(at + stretch).thaw > 0.0:
			for i in range(int(at / SPACING), int((at + stretch) / SPACING)):
				thaw[i] = 1.0
		at += stretch
	at = RUN_OFF + 420.0
	while at < finish_distance_for(count) - 150.0:
		var zone := _zone_at(at)
		var length := rng.randf_range(32.0, 62.0)
		if zone.ice_spacing <= 0.0 or not _allows_ice(at, length):
			at += 12.0
			continue
		ice_patches.append(Vector2(at, at + length))
		for i in range(int(at / SPACING), int((at + length) / SPACING)):
			ice[i] = 1.0
			thaw[i] = 0.0
		at += length + zone.ice_spacing * rng.randf_range(0.6, 1.4)
	ice = _smoothed(ice, 2)
	thaw = _smoothed(thaw, 3)
	snowbanks = _smoothed(snowbanks, 20)
	snowfall = _smoothed(snowfall, 100)
	wind = _smoothed(wind, 100)


## No plough heaps snow inside the gallery, and its road is wet, up to the ice
## that forms where melt water runs out of the end.
func _lay_snow_in_gallery() -> void:
	for i in points.size():
		var inside := plan.in_gallery(i * SPACING, 5.0)
		snowbanks[i] *= 1.0 - inside
		thaw[i] = maxf(thaw[i], plan.in_gallery(i * SPACING, 0.1) * (1.0 - ice[i]))
	thaw = _smoothed(thaw, 3)


## Never in a hairpin, nor where braking for one: that would only be cruel.
func _allows_ice(at: float, length: float) -> bool:
	for i in range(int(at / SPACING), int((at + length + 45.0) / SPACING)):
		if absf(curvatures[i]) > 0.034:
			return false
	return true


## A mountain road climbs steadily, with less slope in its tightest bends.
func _mountain_heights() -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	var height := 0.0
	for i in _flat.size():
		var ease := lerpf(1.0, 0.35, smoothstep(0.02, 0.05, absf(curvatures[i])))
		height += _zone_at(i * SPACING).climb * ease * SPACING
		heights.append(height + 2.6 * _detail.get_noise_1d(i * 0.13))
	return heights


## Marks canyons and dunes, and shapes the road through dunes and riverbeds.
func _shape_zones(heights: PackedFloat32Array) -> void:
	const FADE := 45
	var count := heights.size()
	canyon.resize(count)
	dunes.resize(count)
	for i in count:
		var zone := _zone_at(i * SPACING)
		canyon[i] = float(zone.kind == StageZone.Kind.CANYON)
		dunes[i] = float(zone.kind == StageZone.Kind.DUNES)
	canyon = _smoothed(canyon, FADE)
	dunes = _smoothed(dunes, FADE)
	sand = dunes.duplicate()
	# The track rides up and down over the sand in long, uneven waves.
	var phase := 0.0
	for i in count:
		phase += SPACING / (80.0 + 24.0 * _detail.get_noise_1d(i * 0.4))
		heights[i] += dunes[i] * 1.05 * sin(phase * TAU)

	var rng := RandomNumberGenerator.new()
	rng.seed = def.seed_value + 9
	var at := RUN_OFF + 330.0
	while at < finish_distance_for(count) - 200.0:
		var zone := _zone_at(at)
		if zone.wash_spacing <= 0.0:
			at += 50.0
			continue
		if not _is_plain(at):
			at += 14.0
			continue
		var centre := int(at / SPACING)
		var depth := rng.randf_range(1.2, 1.7)
		for i in range(centre - 22, centre + 23):
			var cut := wash_shape((i - centre) * SPACING)
			heights[i] -= depth * cut
			sand[i] = maxf(sand[i], cut)
		washes.append(at)
		at += zone.wash_spacing * rng.randf_range(0.75, 1.25)


## Cross-section of a riverbed: 1 on its floor, 0 outside the banks.
static func wash_shape(across: float) -> float:
	return 1.0 - smoothstep(5.0, 38.0, absf(across))


## True where the road is straight and has no crest, so a riverbed can cross.
func _is_plain(distance: float) -> bool:
	for i in range(int(distance / SPACING) - 14, int(distance / SPACING) + 15):
		if absf(curvatures[i]) > 0.006:
			return false
	for crest in crests:
		if absf(crest - distance) < 75.0:
			return false
	return true


## Where each riverbed crosses: position and the direction it runs in.
func _wash_lines() -> Array[Transform2D]:
	var lines: Array[Transform2D] = []
	for wash in washes:
		var i := int(wash / SPACING)
		lines.append(Transform2D(headings[i], _flat[i]))
	return lines


func finish_distance_for(count: int) -> float:
	return (count - 1) * SPACING - RUN_OFF


func _smoothed(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var sums := PackedFloat64Array([0.0])
	for value in values:
		sums.append(sums[-1] + value)
	var result := PackedFloat32Array()
	for i in values.size():
		var span := mini(reach, mini(i, values.size() - 1 - i))
		result.append((sums[i + span + 1] - sums[i - span]) / (span * 2 + 1))
	return result


func _set_banking() -> void:
	for curvature in curvatures:
		banks.append(clampf(curvature * 2.2, -0.07, 0.07))
	banks = _smoothed(banks, 5)


func _reverse() -> void:
	var length := road_length()
	points.reverse()
	_flat.reverse()
	headings.reverse()
	curvatures.reverse()
	banks.reverse()
	for i in points.size():
		headings[i] += PI
		curvatures[i] = -curvatures[i]
		banks[i] = -banks[i]
	corners.reverse()
	for corner in corners:
		var start := corner.start
		corner.start = length - corner.end
		corner.end = length - start
		corner.direction = -corner.direction
	crests.reverse()
	for i in crests.size():
		crests[i] = length - crests[i]
	washes.reverse()
	for i in washes.size():
		washes[i] = length - washes[i]
	ice.reverse()
	thaw.reverse()
	snowbanks.reverse()
	snowfall.reverse()
	wind.reverse()
	ice_patches.reverse()
	for i in ice_patches.size():
		ice_patches[i] = Vector2(length - ice_patches[i].y, length - ice_patches[i].x)
	sand.reverse()
	canyon.reverse()
	dunes.reverse()


# --- Queries ----------------------------------------------------------------

func _index_points() -> void:
	for i in _flat.size():
		var cell := Vector2i((_flat[i] / CELL).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := cell + Vector2i(x, y)
				if not _near.has(key):
					_near[key] = PackedInt32Array()
				_near[key].append(i)


func natural_height(x: float, z: float) -> float:
	if mountain:
		var height := mountain.height(x, z) + _detail.get_noise_2d(x, z) * 0.9
		return plan.shape_land(x, z, height) if plan else height
	return _hills.get_noise_2d(x, z) * def.hill_height + _detail.get_noise_2d(x, z) * 1.3


## Height of the land where there is no road.
func landscape(x: float, z: float) -> float:
	var height := natural_height(x, z)
	return height + relief.cut(x, z) + relief.height(x, z, FAR) if relief else height


## Nearest road position as (distance from centreline, index along the road,
## signed offset to the right). Distance is FAR when no road is within 32 m.
func locate(x: float, z: float) -> Vector3:
	return _locate(Vector2(x, z), -1)


## Set skip to ignore the stretch of road around that index.
func _locate(at: Vector2, skip: int) -> Vector3:
	var candidates: PackedInt32Array = _near.get(Vector2i((at / CELL).floor()), PackedInt32Array())
	var best := FAR
	var index := -1
	for i in candidates:
		if skip >= 0 and absi(i - skip) < 60:
			continue
		var d := _flat[i].distance_squared_to(at)
		if d < best:
			best = d
			index = i
	if index < 0:
		return Vector3(FAR, 0, 0)
	# Refine from the nearest point to the nearest spot on the line.
	var along := (at - _flat[index]).dot(Vector2(sin(headings[index]), -cos(headings[index])))
	var exact := clampf(index + along / SPACING, 0.0, _flat.size() - 1.0)
	var low := mini(int(exact), _flat.size() - 2)
	var from := _flat[low]
	var direction := (_flat[low + 1] - from).normalized()
	var t := clampf((at - from).dot(direction), 0.0, SPACING)
	var offset := at - (from + direction * t)
	var signed_offset := offset.dot(Vector2(-direction.y, direction.x))
	return Vector3(offset.length(), low + t / SPACING, signed_offset)


## Smooth position on the centreline at a distance in metres.
func sample(distance: float) -> Vector3:
	var exact := clampf(distance / SPACING, 0.0, points.size() - 1.001)
	var i := int(exact)
	return points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)],
			points[mini(i + 2, points.size() - 1)], exact - i)


func value_at(values: PackedFloat32Array, distance: float) -> float:
	var exact := clampf(distance / SPACING, 0.0, values.size() - 1.001)
	var i := int(exact)
	return lerpf(values[i], values[i + 1], exact - i)


## Transform on the road, facing along it.
func pose(distance: float) -> Transform3D:
	var ahead := (sample(distance + 1.5) - sample(distance - 1.5)).normalized()
	return Transform3D(Basis.looking_at(ahead, Vector3.UP), sample(distance))


func _road_height(place: Vector3) -> float:
	var distance := place.y * SPACING
	var reach := def.half_width + 1.5
	return value_at_height(distance) + value_at(banks, distance) * -clampf(place.z, -reach, reach)


func value_at_height(distance: float) -> float:
	var exact := clampf(distance / SPACING, 0.0, points.size() - 1.001)
	var i := int(exact)
	return lerpf(points[i].y, points[i + 1].y, exact - i)


## Ground height with the road cut into the hills. Returns (height, distance
## to the road centre).
func ground(x: float, z: float) -> Vector2:
	var natural := natural_height(x, z)
	var place := locate(x, z)
	if relief:
		natural += relief.cut(x, z)
	if place.x > 31.0:
		return Vector2(natural + relief.height(x, z, FAR) if relief else natural, place.x)
	var road := _road_height(place)
	# Between two legs of a hairpin, blend both so there is no cliff.
	var other := _locate(Vector2(x, z), int(place.y))
	if other.x < 31.0:
		var a := 1.0 / pow(place.x + 0.1, 4.0)
		var b := 1.0 / pow(other.x + 0.1, 4.0)
		road = (road * a + _road_height(other) * b) / (a + b)
	var edge := def.half_width + 1.8
	var wild := smoothstep(edge, 31.0, place.x)
	var ditch := (place.x - edge - 0.6) / 0.8
	# Snow fills the ditch.
	var height := lerpf(road, natural, wild) - (0.0 if mountain else 0.32 * exp(-ditch * ditch))
	if plan:
		height = plan.fill_behind(place, road, height)
	return Vector2(height + relief.height(x, z, place.x) if relief else height, place.x)


## Height of the drivable surface, including ruts and bumps.
func surface_height(distance: float, offset: float) -> float:
	var centre := sample(distance)
	var bank := value_at(banks, distance)
	var worn := roughness(distance)
	var bumps := _rough.get_noise_2d(distance, offset * 1.5) * worn
	var rut := absf(absf(offset) - 0.8) / 0.32
	return centre.y - bank * offset + bumps - minf(worn, 0.036) * exp(-rut * rut)


## Height of the bumps in metres. Some stretches are far more worn than others.
## Bends stay smoother, so the tyres can hold the road, and so do tarmac and ice.
func roughness(distance: float) -> float:
	var worst: Vector2 = ROUGHNESS[def.biome]
	var worn := lerpf(worst.x, worst.y, smoothstep(-0.15, 0.40, _rough.get_noise_1d(distance / 36.0 + 900.0)))
	worn = lerpf(worn, worst.x, 0.8 * smoothstep(0.002, 0.008, absf(value_at(curvatures, distance))))
	if not ice.is_empty():
		worn = lerpf(worn, SMOOTH, clampf(maxf(value_at(ice, distance), value_at(thaw, distance)), 0.0, 1.0))
	return worn


func surface_at(position: Vector3) -> int:
	var place := locate(position.x, position.z)
	if place.x > def.half_width + 0.35:
		return Surface.Type.ICE if plan and plan.on_ice(position.x, position.z) else def.verge_surface
	var surface := road_surface(place.y * SPACING)
	# The plough leaves some snow along the edges of the tarmac.
	if surface == Surface.Type.WET_TARMAC and place.x > def.half_width - 0.7:
		return def.road_surface
	return surface


## What the track is made of at a distance along it.
func road_surface(distance: float) -> int:
	if not ice.is_empty():
		if value_at(ice, distance) > 0.5:
			return Surface.Type.ICE
		if value_at(thaw, distance) > 0.5:
			return Surface.Type.WET_TARMAC
	return Surface.Type.PACKED_SAND if sand_on_road(distance) > 0.5 else def.road_surface


func sand_on_road(distance: float) -> float:
	return value_at(sand, distance) if not sand.is_empty() else 0.0


## Height of the ploughed snow at a distance along the road. side is -1 on the
## left and 1 on the right.
func snowbank(distance: float, side: int) -> float:
	if snowbanks.is_empty():
		return 0.0
	var lumps := _rough.get_noise_2d(distance * 0.45, side * 60.0) * 0.30 + _detail.get_noise_2d(distance * 0.5, side * 90.0) * 0.35
	return maxf(value_at(snowbanks, distance) * (1.0 + lumps), 0.0)


## Cross-section of a snowbank, 0 to 1. out is metres from the edge of the road.
static func bank_shape(out: float) -> float:
	return smoothstep(0.35, 1.5, out) * (1.0 - 0.72 * smoothstep(1.9, 4.2, out))
