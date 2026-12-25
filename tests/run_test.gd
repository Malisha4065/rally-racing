extends Node3D
## Drives a short stage from countdown to finish and checks the timing.
## Run: godot --headless --fixed-fps 120 --path . res://tests/run_test.tscn

const TICK := 1.0 / 120.0

var _failures := 0
var _stage: Stage
var _car: Car
var _run: StageRun
var _pilot: Autopilot
var _news: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Records.file_path = "user://test_records_run.cfg"
	DirAccess.remove_absolute(Records.file_path)
	_check("clock reads well", Records.clock(462.34) == "7:42.34" and Records.clock(59.999, 1) == "0:59.9"
			and Records.clock(5.05) == "0:05.05" and Records.gap(-1.5) == "-1.50")

	var def := StageDef.new()
	def.length = 480.0
	_stage = Stage.new(def)
	add_child(_stage)
	await _stage.load_around(_stage.path.start_distance())
	_car = Car.new()
	_car.process_mode = Node.PROCESS_MODE_PAUSABLE
	_car.surface_lookup = _stage.path.surface_at
	add_child(_car)
	_car.place(_stage.start_pose())
	_run = StageRun.new(_car, _stage.path)
	_run.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_run)
	_run.counted.connect(func(n: int) -> void: _news.append("count %d" % n))
	_run.split_passed.connect(func(i: int, _t: float) -> void: _news.append("split %d" % i))
	_run.penalised.connect(func(_s: float, reason: String) -> void: _news.append(reason))
	_run.finished.connect(func() -> void: _news.append("finish"))

	_run.begin()
	_car.throttle = 1.0
	_car.brake = 1.0
	var start := _car.global_position
	var waited := 0.0
	var top_revs := 0.0
	while _run.phase != StageRun.Phase.RUNNING and waited < 12.0:
		await _tick()
		waited += TICK
		top_revs = maxf(top_revs, _car.drivetrain.rpm())
	_check("countdown is 5 to go (%.1f s)" % waited, _news == ["count 5", "count 4", "count 3", "count 2", "count 1", "count 0"])
	var moved := (_car.global_position - start) * Vector3(1, 0, 1)
	_check("car is held until go (moved %.2f m)" % moved.length(), moved.length() < 0.1)
	_check("engine can rev on the line (%d rpm)" % top_revs, top_revs > 6000.0)
	_check("still in first gear", _car.drivetrain.gear == 1)

	_news.clear()
	var first := await _drive(0.8)
	_check("splits then finish %s" % [_news], _news == ["split 0", "split 1", "split 2", "finish"])
	_check("clock matches the drive (%.3f against %.3f s)" % [_run.clock, first], absf(_run.clock - first) <= TICK * 1.01)
	_check("splits rise", _run.splits[0] < _run.splits[1] and _run.splits[1] < _run.splits[2] and _run.splits[2] < _run.total())
	_check("no penalty for a clean run", _run.penalty == 0.0)
	_check("first run is a record", _run.is_record and absf(Records.best(_run._id).total - _run.total()) < 0.001)
	var old := _run.total()
	for i in 900:
		await _tick()
	_check("car stops by itself (%.0f m past the line)" % (_stage.progress - _stage.path.finish_distance()),
			_car.held and _car.linear_velocity.length() < 0.2)

	# A slower run with a reset and a shortcut must not replace the record.
	await _stage.load_around(_stage.path.start_distance())
	_car.place(_stage.start_pose())
	_run.begin()
	_check("a new run starts from zero", _run.clock == 0.0 and _run.splits.is_empty() and _run.best.total == old)
	while _run.phase != StageRun.Phase.RUNNING:
		await _tick()
	_news.clear()
	_run.penalise(StageRun.RESET_PENALTY, "Reset")
	for i in 240:
		await _tick()
	var skip := _run.distance + 260.0
	await _stage.load_around(skip)
	_car.place(_stage.pose_at(skip))
	await _tick()
	await _tick()
	_check("skipping road costs time %s" % [_news], _news.slice(0, 2) == ["Reset", "Shortcut"] and _run.penalty == 20.0)
	await _drive(0.5)
	_check("penalties count in the total", absf(_run.total() - _run.clock - 20.0) < 0.001)
	_check("split is compared with the record (%.2f s)" % _run.split_gap(2), _run.split_gap(2) > 0.0)
	_check("a slower run keeps the old record", not _run.is_record and absf(Records.best(_run._id).total - old) < 0.001)

	DirAccess.remove_absolute(Records.file_path)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Drives to the finish and returns the time it took.
func _drive(pace: float) -> float:
	_pilot = Autopilot.new(_car, _stage.path)
	_pilot.pace = pace
	_pilot.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_pilot)
	var time := 0.0
	while _run.phase == StageRun.Phase.RUNNING and time < 120.0:
		await _tick()
		time += TICK
	_pilot.queue_free()
	return time


func _tick() -> void:
	_stage.stream(_car.global_position)
	get_tree().paused = not _stage.is_ready_at(_stage.progress)
	await get_tree().physics_frame
	while get_tree().paused:
		_stage.stream(_car.global_position)
		get_tree().paused = not _stage.is_ready_at(_stage.progress)
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
