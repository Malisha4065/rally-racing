class_name MountainRelief
extends RefCounted
## Shapes a mountain pass around a road that leads roughly north (-Z). Each
## step north has a height, a slope to either side and peaks further out.
## Safe to query from worker threads once built.

const STEP := 16.0  ## Metres between the rows that describe the pass.
const CELL := 32.0
const REACH := 5  ## Cells around the road where the land is fitted to it.
const TREE_LINE := 175.0  ## Metres above the start where trees give up.

var _peaks := FastNoiseLite.new()
var _folds := FastNoiseLite.new()
var _first := 0.0  ## Z of the first row.
var _level := PackedFloat32Array()  ## Per row: height of the road,
var _middle := PackedFloat32Array()  ## where it is from west to east,
var _left := PackedFloat32Array()  ## how far the land rises on each side
var _right := PackedFloat32Array()
var _width := PackedFloat32Array()  ## and within how many metres.
var _bare := PackedFloat32Array()  ## 1 where hairpins need an open view.
var _origin := Vector2.ZERO
var _columns := 0
var _rows := 0
var _fit := PackedFloat32Array()  ## Metres to add so the land meets the road.
var _base := 0.0


func _init(def: StageDef, road: PackedVector3Array, zone_at: Callable) -> void:
	_peaks.seed = def.seed_value + 60
	_peaks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_peaks.frequency = 1.0 / 1500.0
	_peaks.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_peaks.fractal_octaves = 5
	_peaks.fractal_gain = 0.4
	_folds.seed = def.seed_value + 61
	_folds.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_folds.frequency = 1.0 / 210.0
	_folds.fractal_octaves = 3
	_folds.fractal_gain = 0.4
	_base = road[0].y
	_describe(road, zone_at)
	_fit_to(road)


## Averages the road over each row, then evens the rows out.
func _describe(road: PackedVector3Array, zone_at: Callable) -> void:
	var low := INF
	var high := -INF
	for point in road:
		low = minf(low, point.z)
		high = maxf(high, point.z)
	_first = low
	var count := int((high - low) / STEP) + 2
	var sums: Array[PackedFloat32Array] = []
	for n in 7:
		var empty := PackedFloat32Array()
		empty.resize(count)
		sums.append(empty)
	for i in road.size():
		var zone: StageZone = zone_at.call(i * StagePath.SPACING)
		var row := int((road[i].z - low) / STEP)
		var values := [road[i].y, road[i].x, zone.left, zone.right, zone.slope_width,
				float(zone.kind == StageZone.Kind.HAIRPINS), 1.0]
		for n in 7:
			sums[n][row] += values[n]
	for n in 6:
		var last := 0.0
		for row in count:
			if sums[6][row] > 0.0:
				last = sums[n][row] / sums[6][row]
			sums[n][row] = last
	_level = _even(sums[0], 5)
	_middle = _even(sums[1], 9)
	_left = _even(sums[2], 10)
	_right = _even(sums[3], 10)
	_width = _even(sums[4], 10)
	_bare = _even(sums[5], 5)


func _even(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	for _pass in 2:
		var result := PackedFloat32Array()
		for i in values.size():
			var sum := 0.0
			for j in range(i - reach, i + reach + 1):
				sum += values[clampi(j, 0, values.size() - 1)]
			result.append(sum / (reach * 2 + 1))
		values = result
	return values


## Measures how far the rough shape is off along the road, and spreads the
## difference over the land beside it.
func _fit_to(road: PackedVector3Array) -> void:
	var bounds := Rect2(road[0].x, road[0].z, 0.0, 0.0)
	for point in road:
		bounds = bounds.expand(Vector2(point.x, point.z))
	bounds = bounds.grow(CELL * (REACH + 2))
	_origin = bounds.position
	_columns = int(bounds.size.x / CELL) + 2
	_rows = int(bounds.size.y / CELL) + 2
	_fit.resize(_columns * _rows)
	var sums := _fit.duplicate()
	var weights := _fit.duplicate()
	for i in range(0, road.size(), 4):
		var off := road[i].y - _shape(road[i].x, road[i].z)
		var at := (Vector2(road[i].x, road[i].z) - _origin) / CELL
		var cell := Vector2i(at.floor())
		for y in range(cell.y - REACH, cell.y + REACH + 2):
			for x in range(cell.x - REACH, cell.x + REACH + 2):
				var away := at.distance_to(Vector2(x, y))
				if away >= REACH:
					continue
				var weight := (1.0 - away / REACH) ** 2 / (away * away + 0.12) ** 2
				sums[y * _columns + x] += weight * off
				weights[y * _columns + x] += weight
	for i in _fit.size():
		# The small constant lets the change die out far from the road.
		_fit[i] = sums[i] / (weights[i] + 0.004)


## The pass as described by its rows, before it is fitted to the road.
func _shape(x: float, z: float) -> float:
	var exact := clampf((z - _first) / STEP, 0.0, _level.size() - 1.001)
	var row := int(exact)
	var part := exact - row
	var side := x - lerpf(_middle[row], _middle[row + 1], part)
	var rise := lerpf(_left[row], _left[row + 1], part) if side < 0.0 else lerpf(_right[row], _right[row + 1], part)
	var width := lerpf(_width[row], _width[row + 1], part)
	var out := side * side
	# Ridges and gullies, and the high peaks beyond them.
	var beyond := maxf(absf(side) - 60.0, maxf(_first - z, z - _first - _level.size() * STEP))
	var fold := _folds.get_noise_2d(x, z) * 34.0 * smoothstep(-20.0, 240.0, beyond)
	var peak := (_peaks.get_noise_2d(x, z) * 0.5 + 0.5) * 430.0 * smoothstep(120.0, 1500.0, beyond)
	return lerpf(_level[row], _level[row + 1], part) + rise * out / (out + width * width) + fold + peak


func height(x: float, z: float) -> float:
	return _shape(x, z) + _between(_fit, x, z)


## Smooth value between the grid points. Weighs nine of them, as fewer would
## leave creases or steps on a slope.
func _between(values: PackedFloat32Array, x: float, z: float) -> float:
	var across := (x - _origin.x) / CELL
	var down := (z - _origin.y) / CELL
	var column := int(across + 0.5)
	var row := int(down + 0.5)
	if across < 1.0 or down < 1.0 or column >= _columns - 1 or row >= _rows - 1:
		return 0.0
	var u := across - column
	var v := down - row
	var u0 := 0.5 * (0.5 - u) * (0.5 - u)
	var u1 := 0.75 - u * u
	var u2 := 0.5 * (0.5 + u) * (0.5 + u)
	var i := row * _columns + column
	var above := i - _columns
	var below := i + _columns
	return (values[above - 1] * u0 + values[above] * u1 + values[above + 1] * u2) * 0.5 * (0.5 - v) * (0.5 - v) \
			+ (values[i - 1] * u0 + values[i] * u1 + values[i + 1] * u2) * (0.75 - v * v) \
			+ (values[below - 1] * u0 + values[below] * u1 + values[below + 1] * u2) * 0.5 * (0.5 + v) * (0.5 + v)


## How well trees grow: 1 in the valley, 0 above the tree line. They keep away
## from the hairpins, so the road below stays in view.
func woods(_x: float, z: float, ground: float) -> float:
	var row := clampi(int((z - _first) / STEP), 0, _bare.size() - 1)
	return (1.0 - smoothstep(TREE_LINE - 70.0, TREE_LINE + 20.0, ground - _base)) * (1.0 - 0.93 * _bare[row])
