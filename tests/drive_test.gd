extends Node3D
## The autopilot drives part of the stage and must reach the end cleanly.
## Run: godot --headless --fixed-fps 120 --path . res://tests/drive_test.tscn -- <from m> <to m> [stage id] [car]

var _failures := 0
var _stage: Stage


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	var from := float(args[0])
	var to := float(args[1])
	_stage = Stage.new(StageDef.find(args[2] if args.size() > 2 else ""))
	add_child(_stage)
	from += _stage.path.start_distance()
	to += _stage.path.start_distance()
	await _stage.load_around(from)
	var car := Car.new(CarSpec.find(args[3] if args.size() > 3 else ""))
	car.process_mode = Node.PROCESS_MODE_PAUSABLE
	car.surface_lookup = _stage.path.surface_at
	add_child(car)
	car.place(_stage.pose_at(from))
	var pilot := Autopilot.new(car, _stage.path)
	pilot.process_mode = Node.PROCESS_MODE_PAUSABLE
	pilot.distance = from
	add_child(pilot)

	var codriver := Codriver.new(_stage.path)
	codriver.mode = Codriver.Mode.OFF
	codriver.restart(from)
	add_child(codriver)
	var late := PackedStringArray()
	var calls := [0]
	codriver.called.connect(func(note: PaceNote) -> void:
		calls[0] += 1
		if note.at < pilot.distance:
			late.append(" ".join(note.words())))

	var time := 0.0
	var off_road := 0.0
	var airborne := 0.0
	var stuck := 0.0
	var widest := 0.0
	var top := 0.0
	var lowest_up := 1.0
	var deepest := 0.0
	var limit := (to - from) / 8.0
	var trouble := PackedStringArray()
	var was_off := false
	var knocks := 0.0
	while pilot.distance < to and time < limit and stuck < 6.0:
		# The simulation runs faster than real time, so let streaming keep up.
		_stage.stream(car.global_position)
		get_tree().paused = not _stage.is_ready_at(pilot.distance)
		await get_tree().physics_frame
		if get_tree().paused:
			continue
		time += 1.0 / 120.0
		codriver.advance(pilot.distance, car.linear_velocity.length(), 1.0 / 120.0)
		var place := _stage.path.locate(car.global_position.x, car.global_position.z)
		widest = maxf(widest, place.x)
		off_road += 1.0 / 120.0 if place.x > _stage.def.half_width + 0.5 else 0.0
		var is_off := place.x > _stage.def.half_width + 0.5
		if (is_off and not was_off) or car.damage.total() > knocks + 0.02:
			trouble.append("%.0f m at %.0f km/h" % [pilot.distance - _stage.path.start_distance(), car.forward_speed() * 3.6])
		was_off = is_off
		knocks = car.damage.total()
		airborne += 1.0 / 120.0 if car.wheels.all(func(w: Car.Wheel) -> bool: return not w.grounded) else 0.0
		stuck = stuck + 1.0 / 120.0 if car.linear_velocity.length() < 1.0 else 0.0
		top = maxf(top, car.forward_speed())
		lowest_up = minf(lowest_up, car.global_basis.y.y)
		deepest = minf(deepest, car.global_position.y - _stage.path.ground(
				car.global_position.x, car.global_position.z).x)
	print("%.1f to %.1f km in %.0f s, average %.0f km/h, top %.0f km/h, airborne %.1f s" % [
		(from - _stage.path.start_distance()) / 1000.0, (pilot.distance - _stage.path.start_distance()) / 1000.0,
		time, (pilot.distance - from) / time * 3.6, top * 3.6, airborne])
	if not trouble.is_empty():
		print("  left the road or hit something: ", ", ".join(trouble.slice(0, 8)))
	_check("reaches the end", pilot.distance >= to)
	_check("stays near the road (%.1f m at worst)" % widest, widest < 9.0)
	_check("little time off the road (%.1f s)" % off_road, off_road < time * 0.06)
	_check("never rolls (%.2f)" % lowest_up, lowest_up > 0.6)
	_check("never falls through the ground (%.2f m)" % deepest, deepest > -0.6)
	_check("no damage from clean driving (%.2f)" % car.damage.total(), car.damage.total() < 0.15)
	_check("codriver read %d notes in time (%d missed, late: %s)" % [calls[0], codriver.missed, late],
			calls[0] > (to - from) / 250.0 and codriver.missed == 0 and late.is_empty())
	get_tree().paused = false
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
