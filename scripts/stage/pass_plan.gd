class_name PassPlan
extends RefCounted
## Decides where the snow gallery, frozen lake, stone walls and houses of a
## mountain pass go, so that the road, the land and the trees make room.
## Safe to query from worker threads once built.

const GALLERY_LENGTH := 170.0
const GALLERY_SIDE := 1.35  ## Metres from the edge of the road to its walls.
const GALLERY_TOP := 5.75
const LAKE_RADIUS := 92.0
const CELL := 32.0

class House:
	var model := ""
	var at := Transform3D.IDENTITY
	var size := Vector3.ZERO  ## Of the box a car hits, centred on `at`.
	var paint := 0.0

class Wall:
	var from := 0.0
	var to := 0.0
	var side := 1

var gallery := Vector2.ZERO  ## Where it starts and ends along the road.
var gallery_side := -1  ## The side where the mountain is.
var lake := Vector3.ZERO  ## x, height of the ice, z.
var has_lake := false
var houses: Array[House] = []
var walls: Array[Wall] = []
var fences: Array[Transform3D] = []
var bales: Array[Transform3D] = []

var _path: StagePath
var _rng := RandomNumberGenerator.new()
var _shore := FastNoiseLite.new()
var _built := {}  ## Cell -> Array of Vector3(x, z, radius) that is taken.
var _village := Vector2(INF, -INF)


func _init(path: StagePath) -> void:
	_path = path
	_rng.seed = path.def.seed_value + 80
	_shore.seed = path.def.seed_value + 81
	_shore.frequency = 0.55
	var last := StagePath.RUN_OFF
	for zone in path.def.zones:
		last += zone.length
	_village = Vector2(last - path.def.zones[-1].length, last)
	if path.def.reversed:
		_village = Vector2(path.road_length() - _village.y, path.road_length() - _village.x)
	_find_lake()
	_find_gallery()


## Everything that needs to know the finished ground.
func build() -> void:
	_line_walls()
	_place_village()
	_place_huts()


# --- Lake -------------------------------------------------------------------

## The flattest open ground beside the first two kilometres.
func _find_lake() -> void:
	var best := INF
	for distance in range(int(StagePath.RUN_OFF) + 260, 1800, 40):
		var at: float = distance if not _path.def.reversed else _path.road_length() - distance
		var centre := _path.sample(at)
		var heading := _path.value_at(_path.headings, at)
		for side: int in [-1, 1]:
			var spot := centre + Vector3(cos(heading), 0.0, sin(heading)) * side * (LAKE_RADIUS + 22.0)
			var low := INF
			var high := -INF
			for i in 12:
				var way := Vector2.from_angle(i * TAU / 12.0) * LAKE_RADIUS * (0.55 if i % 2 else 1.0)
				var height := _path.natural_height(spot.x + way.x, spot.z + way.y)
				low = minf(low, height)
				high = maxf(high, height)
			var road := INF
			for i in range(0, _path.points.size(), 4):
				var point := _path.points[i]
				var away := Vector2(point.x - spot.x, point.z - spot.z).length()
				if away < LAKE_RADIUS + 14.0:
					road = -INF
				elif away < LAKE_RADIUS + 45.0:
					road = minf(road, point.y)
			if road == -INF or road == INF:
				continue
			var level := minf(road - 1.6, low + 0.35 * (high - low))
			var score := high - low + absf(low - level) * 0.5 + absf(road - 1.6 - level) * 1.2
			if score < best:
				best = score
				lake = Vector3(spot.x, level, spot.z)
				has_lake = true


## 1 out on the ice, 0 where the lake no longer shapes the land.
func _in_lake(x: float, z: float) -> float:
	var away := Vector2(x - lake.x, z - lake.z)
	var far := away.length()
	if not has_lake or far > LAKE_RADIUS * 1.9:
		return 0.0
	var way := away / maxf(far, 0.01)
	var shore := LAKE_RADIUS * (0.90 + 0.22 * _shore.get_noise_2d(way.x * 2.0, way.y * 2.0))
	return 1.0 - smoothstep(shore, shore + 58.0, far)


func on_ice(x: float, z: float) -> bool:
	return _in_lake(x, z) > 0.999


# --- Gallery ----------------------------------------------------------------

## High on the pass, where the mountain is on one side and a drop on the
## other, ending where the road is frozen.
func _find_gallery() -> void:
	var best := 0.0
	for patch in _path.ice_patches:
		var to := patch.x + 5.0
		var from := to - GALLERY_LENGTH
		if from < StagePath.RUN_OFF + 100.0:
			continue
		var steepest := 0.0
		for i in range(int(from / StagePath.SPACING) - 6, int(to / StagePath.SPACING) + 4):
			steepest = maxf(steepest, absf(_path.curvatures[i]))
		if steepest > 0.024:
			continue
		for side: int in [-1, 1]:
			var rise := INF
			var drop := INF
			for i in 9:
				var at := lerpf(from, to, i / 8.0)
				rise = minf(rise, _beside(at, side * 34.0))
				drop = minf(drop, -_beside(at, side * -34.0))
			if rise < 12.0:
				continue
			var score := minf(rise, 35.0) + clampf(drop, 0.0, 30.0)
			if score > best:
				best = score
				gallery = Vector2(from, to)
				gallery_side = side


## How much higher than the road the land is, some metres to the right of it.
func _beside(distance: float, offset: float) -> float:
	var centre := _path.sample(distance)
	var heading := _path.value_at(_path.headings, distance)
	return _path.ground(centre.x + cos(heading) * offset, centre.z + sin(heading) * offset).x - centre.y


func has_gallery() -> bool:
	return gallery.y > gallery.x


## 1 inside the gallery, fading out over some metres beyond its ends.
func in_gallery(distance: float, fade := 1.0) -> float:
	if not has_gallery():
		return 0.0
	return smoothstep(gallery.x - fade, gallery.x, distance) * (1.0 - smoothstep(gallery.y, gallery.y + fade, distance))


# --- Shaping the land -------------------------------------------------------

## The land before the road is cut into it.
func shape_land(x: float, z: float, height: float) -> float:
	var share := _in_lake(x, z)
	return lerpf(height, lake.y, share) if share > 0.0 else height


## Earth and snow are heaped against the back of the gallery, up to its roof.
func fill_behind(place: Vector3, road: float, height: float) -> float:
	var distance := place.y * StagePath.SPACING
	var share := in_gallery(distance, 9.0)
	if share <= 0.0 or place.z * gallery_side < 0.0:
		return height
	var out := place.x - _path.def.half_width - GALLERY_SIDE
	var top := road + GALLERY_TOP + maxf(out - 2.0, 0.0) * 0.28
	return maxf(height, lerpf(height, top, share * smoothstep(0.75, 1.9, out) * (1.0 - smoothstep(20.0, 26.0, place.x))))


# --- Walls ------------------------------------------------------------------

## Low stone walls where the edge falls away: along the summit, and round the
## outside of tight bends.
func _line_walls() -> void:
	const STEP := 6.0
	for side: int in [-1, 1]:
		var from := -1.0
		var distance := StagePath.RUN_OFF + 40.0
		while distance < _path.finish_distance() - 30.0:
			var wanted := false
			if in_gallery(distance, 1.0) == 0.0 and distance < _village.x:
				var drop := -_beside(distance, side * 15.0)
				var tight := 0.0
				for ahead: float in [-22.0, -10.0, 0.0, 10.0, 22.0]:
					tight = maxf(tight, -side * _path.value_at(_path.curvatures, distance + ahead))
				wanted = drop > 4.5 or (drop > 1.5 and tight > 0.018)
			if wanted and from < 0.0:
				from = distance
			elif not wanted and from >= 0.0:
				if distance - from >= 24.0:
					var wall := Wall.new()
					wall.from = from
					wall.to = distance - STEP
					wall.side = side
					walls.append(wall)
				from = -1.0
			distance += STEP


# --- Village ----------------------------------------------------------------

const MODELS := {
	"chalet": Vector3(8.8, 9.0, 8.6), "cabin": Vector3(6.8, 7.0, 6.8),
	"barn": Vector3(11.3, 8.0, 6.9), "chapel": Vector3(6.4, 12.0, 11.6),
}


func _place_village() -> void:
	var half := _path.def.half_width
	var from := maxf(_village.x + 40.0, StagePath.RUN_OFF + 20.0)
	var to := minf(_village.y - 14.0, _path.finish_distance() + 60.0)
	# The chapel comes first, as it needs the most room.
	var middle := lerpf(from, to, 0.5)
	for i in 60:
		var at := middle + (i / 2) * 9.0 * (1 if i % 2 else -1)
		if _try_house("chapel", at, 1 if i % 4 < 2 else -1, half + 5.5 + 5.8):
			break
	for side: int in [-1, 1]:
		var at := from + _rng.randf_range(0.0, 60.0)
		while at < to:
			var luck := _rng.randf()
			var model := "chalet" if luck < 0.45 else "cabin" if luck < 0.78 else "barn"
			var size: Vector3 = MODELS[model]
			var back := half + 3.0 + _rng.randf_range(0.0, 1.0) * _rng.randf_range(0.0, 7.0) + size.z * 0.5
			if model == "chalet":
				back += 1.2  # Room for its balcony.
			if _try_house(model, at + size.x * 0.5, side, back):
				# Close together round the chapel, scattered further out.
				at += size.x + _rng.randf_range(3.0, 13.0) * lerpf(1.0, 5.0, absf(at - middle) / (to - from) * 2.0)
			else:
				at += 5.0
	# A second row further back, where the land allows it.
	for i in 45:
		_try_house(["chalet", "cabin", "cabin", "barn"][_rng.randi() % 4], middle + (to - from) * 0.5 * _rng.randf() * _rng.randf_range(-1.0, 1.0),
				-1 if _rng.randf() < 0.5 else 1, half + _rng.randf_range(17.0, 27.0))
	_place_barriers(from, to)


func _try_house(model: String, distance: float, side: int, back: float) -> bool:
	var size: Vector3 = MODELS[model]
	var centre := _path.sample(distance)
	var heading := _path.value_at(_path.headings, distance)
	var out := Vector3(cos(heading), 0.0, sin(heading)) * side
	var spot := centre + out * back
	# The front of a model faces +Z, towards the road.
	var turn := Basis.looking_at(out).rotated(Vector3.UP, _rng.randf_range(-0.07, 0.07))
	var low := INF
	var high := -INF
	var front := INF
	for x: float in [-0.5, 0.0, 0.5]:
		for z: float in [-0.5, 0.0, 0.5]:
			var corner := spot + turn * Vector3(size.x * x, 0.0, size.z * z)
			var ground := _path.ground(corner.x, corner.z)
			if ground.y < _path.def.half_width + 2.6:
				return false
			low = minf(low, ground.x)
			high = maxf(high, ground.x)
			if z > 0.0:
				front = minf(front, ground.x)
	if high - low > 3.4:
		return false
	var radius := Vector2(size.x, size.z).length() * 0.5
	if is_built_on(spot.x, spot.z, radius * 0.88 + 0.8):
		return false
	if gap_to_start(spot) < radius + 3.0:
		return false
	var house := House.new()
	house.model = model
	house.size = size
	house.paint = _rng.randf()
	spot.y = maxf(front, low + 0.35 * (high - low)) - 0.05
	house.at = Transform3D(turn, spot)
	houses.append(house)
	_take(spot, radius)
	return true


## Distance to the nearest arch at the start or finish.
func gap_to_start(spot: Vector3) -> float:
	return minf(spot.distance_to(_path.sample(_path.start_distance())), spot.distance_to(_path.sample(_path.finish_distance())))


## Straw bales outside the tight corners, and fences between the houses.
func _place_barriers(from: float, to: float) -> void:
	var edge := _path.def.half_width
	for corner in _path.corners:
		if corner.grade > 3 or corner.start < from or corner.end > to:
			continue
		var at := corner.start + 4.0
		while at < corner.end - 2.0:
			var pose := _beside_road(at, -corner.direction, edge + 1.75)
			if not is_built_on(pose.origin.x, pose.origin.z, 0.6):
				bales.append(pose)
			at += 1.42
	for side: int in [-1, 1]:
		var at := from
		var left := 0
		while at < to:
			if left == 0 and _rng.randf() < 0.10:
				left = _rng.randi_range(3, 9)
			if left > 0:
				left -= 1
				var pose := _beside_road(at, side, edge + 2.5)
				var tight := absf(_path.value_at(_path.curvatures, at)) > 0.02
				if not tight and not is_built_on(pose.origin.x, pose.origin.z, 2.0) and gap_to_start(pose.origin) > 7.0:
					fences.append(pose)
			at += 4.0


## A place beside the road, with X along it and on the ground.
func _beside_road(distance: float, side: int, out: float) -> Transform3D:
	var centre := _path.sample(distance)
	var heading := _path.value_at(_path.headings, distance)
	var spot := centre + Vector3(cos(heading), 0.0, sin(heading)) * side * out
	spot.y = _path.ground(spot.x, spot.z).x
	return Transform3D(Basis(Vector3.UP, PI / 2 - heading), spot)


## Fishing huts out on the ice.
func _place_huts() -> void:
	if not has_lake:
		return
	for i in 5:
		var way := Vector2.from_angle(_rng.randf() * TAU) * LAKE_RADIUS * _rng.randf_range(0.15, 0.62)
		var hut := House.new()
		hut.model = "hut"
		hut.size = Vector3(2.1, 2.4, 2.6)
		hut.paint = i / 5.0 + 0.05
		hut.at = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(lake.x + way.x, lake.y, lake.z + way.y))
		if not is_built_on(hut.at.origin.x, hut.at.origin.z, 9.0):
			houses.append(hut)
			_take(hut.at.origin, 2.0)


# --- Room for them ----------------------------------------------------------

func _take(spot: Vector3, radius: float) -> void:
	for x in range(floori((spot.x - radius - 16.0) / CELL), floori((spot.x + radius + 16.0) / CELL) + 1):
		for z in range(floori((spot.z - radius - 16.0) / CELL), floori((spot.z + radius + 16.0) / CELL) + 1):
			var key := Vector2i(x, z)
			if not _built.has(key):
				_built[key] = PackedVector3Array()
			var taken: PackedVector3Array = _built[key]
			taken.append(Vector3(spot.x, spot.z, radius))
			_built[key] = taken


## True when a building stands within some metres of a spot.
func is_built_on(x: float, z: float, room := 0.0) -> bool:
	for circle: Vector3 in _built.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedVector3Array()):
		if Vector2(x - circle.x, z - circle.y).length() < circle.z + room:
			return true
	return false


## How much of the wood is left standing at a spot, from 0 to 1. place is what
## StagePath.locate says about it.
func woods(x: float, z: float, place: Vector3) -> float:
	if _in_lake(x, z) > 0.55 or is_built_on(x, z, 1.5):
		return 0.0
	var distance := place.y * StagePath.SPACING
	if place.x < 31.0:
		if distance > _village.x - 30.0 and distance < _village.y + 40.0:
			return 0.16
		# Nothing grows on the roof of the gallery.
		if in_gallery(distance, 14.0) > 0.0:
			return 0.0
	return 1.0
