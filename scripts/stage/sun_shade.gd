class_name SunShade
extends RefCounted
## Works out once where hills and cliffs block the sun. The ground uses it
## beyond the reach of the real shadows, so shade does not appear on approach.

const CELL := 16.0
const MARGIN := 500.0

var texture: ImageTexture
var area := Rect2()  ## The part of the stage it covers.

var _path: StagePath
var _columns := 0
var _rows := 0
var _heights := PackedFloat32Array()
var _lines := []


## to_sun points from the ground to the sun.
func _init(path: StagePath, to_sun: Vector3) -> void:
	_path = path
	area = Rect2(Vector2(path.points[0].x, path.points[0].z), Vector2.ZERO)
	for point in path.points:
		area = area.expand(Vector2(point.x, point.z))
	area = area.grow(MARGIN)
	_columns = ceili(area.size.x / CELL)
	_rows = ceili(area.size.y / CELL)
	area.size = Vector2(_columns, _rows) * CELL
	_lines.resize(_rows)
	var task := WorkerThreadPool.add_group_task(_measure, _rows)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for line: PackedFloat32Array in _lines:
		_heights.append_array(line)
	_lines.clear()
	texture = _cast(to_sun)
	_heights.clear()


## Runs on worker threads.
func _measure(row: int) -> void:
	var line := PackedFloat32Array()
	line.resize(_columns)
	for x in _columns:
		var at := area.position + Vector2(x + 0.5, row + 0.5) * CELL
		line[x] = _path.landscape(at.x, at.y)
	_lines[row] = line


## Sweeps away from the sun, carrying the top edge of the shadow along.
func _cast(to_sun: Vector3) -> ImageTexture:
	var by_rows := absf(to_sun.z) >= absf(to_sun.x)
	var lead := to_sun.z if by_rows else to_sun.x
	var lean := (to_sun.x if by_rows else to_sun.z) / absf(lead)
	var fall := CELL * to_sun.y / absf(lead)
	var lines := _rows if by_rows else _columns
	var length := _columns if by_rows else _rows
	var pixels := PackedByteArray()
	pixels.resize(_columns * _rows)
	var before := PackedFloat32Array()  # Top of the shadow on the line before.
	before.resize(length)
	before.fill(-INF)
	for n in lines:
		var line := lines - 1 - n if lead > 0.0 else n
		var tops := PackedFloat32Array()
		tops.resize(length)
		for i in length:
			var from := clampf(i + lean, 0.0, length - 1.0)
			var low := int(from)
			var high := mini(low + 1, length - 1)
			var top := lerpf(before[low], before[high], from - low) - fall if n > 0 else -1.0e6
			var at := line * _columns + i if by_rows else i * _columns + line
			var height := _heights[at]
			tops[i] = maxf(top, height)
			var edge := n == 0 or i == 0 or i == length - 1 or n == lines - 1
			pixels[at] = 255 if edge else int(255.0 * (1.0 - smoothstep(0.5, 5.0, top - height)))
		before = tops
	return ImageTexture.create_from_image(Image.create_from_data(_columns, _rows, false, Image.FORMAT_L8, pixels))
