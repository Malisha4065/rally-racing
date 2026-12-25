class_name DesertRelief
extends RefCounted
## Mesas, canyons, dunes and riverbeds of a desert, placed around the road.
## Safe to query from worker threads.

const CELL := 32.0
const MARGIN := 192.0  ## Beyond this everything counts as far from the road.
const CLEAR := 44.0  ## No cliffs or dunes this close to the road,
const OPEN := 150.0  ## fewer than elsewhere up to here.

var _mesas := FastNoiseLite.new()
var _edges := FastNoiseLite.new()
var _dunes := FastNoiseLite.new()
var _origin := Vector2.ZERO
var _columns := 0
var _rows := 0
var _away := PackedFloat32Array()  ## Metres to the road at each grid point,
var _canyon := PackedFloat32Array()  ## and how much the nearest road is in
var _near_dunes := PackedFloat32Array()  ## a canyon or among dunes.
var _nearest := PackedInt32Array()
var _washes: Array[Transform2D] = []


func _init(def: StageDef, road: PackedVector2Array, canyon: PackedFloat32Array,
		dunes: PackedFloat32Array, washes: Array[Transform2D]) -> void:
	_mesas.seed = def.seed_value + 40
	_mesas.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_mesas.frequency = 1.0 / 620.0
	_mesas.fractal_octaves = 3
	_mesas.fractal_gain = 0.42
	_edges.seed = def.seed_value + 41
	_edges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_edges.frequency = 1.0 / 46.0
	_edges.fractal_octaves = 3
	_dunes.seed = def.seed_value + 42
	_dunes.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_dunes.frequency = 1.0 / 420.0
	_dunes.fractal_octaves = 2
	_washes = washes
	_measure(road, canyon, dunes)


## Spreads the distance to the road, and what is there, over a coarse grid.
func _measure(road: PackedVector2Array, canyon: PackedFloat32Array, dunes: PackedFloat32Array) -> void:
	var bounds := Rect2(road[0], Vector2.ZERO)
	for point in road:
		bounds = bounds.expand(point)
	bounds = bounds.grow(MARGIN + CELL)
	_origin = bounds.position
	_columns = int(bounds.size.x / CELL) + 2
	_rows = int(bounds.size.y / CELL) + 2
	var count := _columns * _rows
	_nearest.resize(count)
	_nearest.fill(-1)
	_away.resize(count)
	_away.fill(1.0e6)
	for i in range(0, road.size(), 4):
		var cell := Vector2i(((road[i] - _origin) / CELL).floor())
		for x in range(cell.x - 1, cell.x + 3):
			for y in range(cell.y - 1, cell.y + 3):
				_offer(y * _columns + x, i, road)
	for back: int in [1, -1]:
		for n in count:
			var i := n if back == 1 else count - 1 - n
			var x := i % _columns
			var y := i / _columns
			for step: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)]:
				var beside := Vector2i(x, y) + step * back
				if beside.x >= 0 and beside.x < _columns and beside.y >= 0 and beside.y < _rows:
					var known := _nearest[beside.y * _columns + beside.x]
					if known >= 0:
						_offer(i, known, road)
	_canyon.resize(count)
	_near_dunes.resize(count)
	for i in count:
		_canyon[i] = canyon[_nearest[i]]
		_near_dunes[i] = dunes[_nearest[i]]
	_nearest.clear()


## Notes a road point for a grid point if it is the closest one so far.
func _offer(at: int, index: int, road: PackedVector2Array) -> void:
	var gap := road[index].distance_to(_origin + Vector2(at % _columns, at / _columns) * CELL)
	if gap < _away[at]:
		_away[at] = gap
		_nearest[at] = index


## Values between the grid points: metres to the road, canyon and dunes.
func _around(x: float, z: float) -> Vector3:
	var at := (Vector2(x, z) - _origin) / CELL
	var cell := Vector2i(at.floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= _columns - 1 or cell.y >= _rows - 1:
		return Vector3(1.0e6, 0.0, 0.0)
	var part := at - Vector2(cell)
	var i := cell.y * _columns + cell.x
	var j := i + _columns
	var a := (1.0 - part.x) * (1.0 - part.y)
	var b := part.x * (1.0 - part.y)
	var c := (1.0 - part.x) * part.y
	var d := part.x * part.y
	return Vector3(
			_away[i] * a + _away[i + 1] * b + _away[j] * c + _away[j + 1] * d,
			_canyon[i] * a + _canyon[i + 1] * b + _canyon[j] * c + _canyon[j + 1] * d,
			_near_dunes[i] * a + _near_dunes[i + 1] * b + _near_dunes[j] * c + _near_dunes[j + 1] * d)


## 1 where dunes reach the nearest part of the road, 0 elsewhere.
func dunes_at(x: float, z: float) -> float:
	return _around(x, z).z


## How much the ground rises here above the rolling plain. exact is the
## distance to the road where it is known, within about 30 m of it.
func height(x: float, z: float, exact: float) -> float:
	if exact < 9.0:
		return 0.0
	var around := _around(x, z)
	var gap := lerpf(exact, around.x, smoothstep(20.0, 30.0, exact)) if exact < 31.0 else around.x
	var near_dunes := around.z
	if gap <= CLEAR and around.y < 0.01 and near_dunes < 0.01:
		return 0.0
	var edge := _edges.get_noise_2d(x, z)
	var rise := 0.0
	var mesa := -1.0
	if gap > CLEAR:
		# No mesas in the sand sea; elsewhere they keep back from the road.
		mesa = _mesas.get_noise_2d(x, z) * 1.25 + edge * 0.045 \
				- (1.0 - smoothstep(CLEAR, OPEN, gap)) * 0.34 - near_dunes * (1.0 - smoothstep(200.0, 500.0, gap)) * 0.5
		# Fallen rock at the foot, then two walls with a ledge between them.
		rise = 11.0 * smoothstep(-0.02, 0.17, mesa) + 27.0 * smoothstep(0.17, 0.195, mesa) \
				+ 7.0 * smoothstep(0.195, 0.33, mesa) + 30.0 * smoothstep(0.33, 0.352, mesa) \
				+ 6.0 * smoothstep(0.352, 0.6, mesa)
	if around.y > 0.01:
		rise = maxf(rise, _walls(x, z, gap, around.y, edge))
	# Dunes have a gentle windward side and a steep lee.
	var free := maxf(smoothstep(CLEAR, OPEN, gap), near_dunes * smoothstep(9.0, 34.0, gap))
	var sandy := maxf(smoothstep(0.05, 0.4, _dunes.get_noise_2d(x, z)), near_dunes) \
			* (1.0 - smoothstep(-0.2, -0.02, mesa)) * free * (1.0 - around.y)
	if sandy > 0.0:
		var across := (x * 0.83 + z * 0.56) / 74.0 + _dunes.get_noise_2d(x * 2.1 + 900.0, z * 2.1) * 2.6
		var wave := across - floorf(across)
		var crest := smoothstep(0.0, 0.74, wave) if wave < 0.74 else 1.0 - smoothstep(0.74, 1.0, wave)
		rise += sandy * crest * (5.5 + 2.5 * near_dunes + 3.5 * _dunes.get_noise_2d(x * 3.0, z * 3.0 + 400.0))
	return rise


## Rock walls on both sides of a canyon road, now close, now further back.
func _walls(x: float, z: float, gap: float, canyon: float, edge: float) -> float:
	var room := 19.0 + 26.0 * _mesas.get_noise_2d(x * 4.0 + 300.0, z * 4.0) + 5.0 * edge
	var into := gap - maxf(room, 12.0) - (1.0 - canyon) * 45.0
	var wall := 3.5 * smoothstep(-3.0, 2.0, into) + 17.0 * smoothstep(1.0, 5.0, into) \
			+ 5.0 * smoothstep(6.0, 24.0, into) + 19.0 * smoothstep(22.0, 27.0, into) + 4.0 * smoothstep(27.0, 60.0, into)
	return wall * smoothstep(0.0, 0.5, canyon) * (1.0 - smoothstep(120.0, 230.0, gap))


## Dry riverbeds, which wind away from where they cross the road.
func cut(x: float, z: float) -> float:
	var depth := 0.0
	for line in _washes:
		var offset := Vector2(x, z) - line.origin
		if offset.length_squared() > 240.0 * 240.0:
			continue
		var side := offset.dot(line.x)
		var bend := smoothstep(12.0, 90.0, absf(side)) * 26.0 * _edges.get_noise_2d(side * 0.35, line.origin.x)
		var across := offset.dot(line.y) - bend
		depth = maxf(depth, StagePath.wash_shape(across) * (1.0 - smoothstep(120.0, 235.0, absf(side))))
	return -2.0 * depth
