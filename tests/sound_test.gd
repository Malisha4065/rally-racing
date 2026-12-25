extends Node3D
## Checks that the right sounds play at the right moments.
## Run: godot --headless --fixed-fps 120 --path . res://tests/sound_test.tscn

var _failures := 0
var _car: Car
var _sound: CarSound


func _ready() -> void:
	add_child(TestArea.new())
	_car = Car.new(CarSpec.find(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else ""))
	add_child(_car)
	_sound = CarSound.new(_car)
	add_child(_sound)
	_car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	await _wait(1.5)

	var missing := 0
	for shot: String in _sound._library:
		for stream: AudioStream in _sound._library[shot]:
			missing += 0 if stream else 1
	var endless := 0
	for loop: String in _sound._loops:
		endless += 1 if _sound._loops[loop].stream.loop_mode == AudioStreamWAV.LOOP_FORWARD else 0
	_check("all one-shot sounds load", missing == 0)
	_check("all road and turbo loops repeat", endless == CarSound.LOOPS.size())
	var engine := _sound._engine
	var bad := 0
	for i in engine._mix.stream_count:
		var loop: AudioStreamWAV = engine._mix.get_sync_stream(i)
		if loop.loop_mode != AudioStreamWAV.LOOP_FORWARD or absf(loop.get_length() - 2.048) > 0.001:
			bad += 1
	_check("engine loops repeat and have equal length", bad == 0)

	# At any revs the blend must keep an even loudness.
	var uneven := 0.0
	for rpm in range(900, 8000, 50):
		var power := 0.0
		for i in engine.bands.size():
			power += pow(EngineSound._share(engine.bands, i, rpm), 2.0)
		uneven = maxf(uneven, absf(power - 1.0))
	_check("engine loops blend evenly", uneven < 0.01)

	_check("idles without any knocks", _count("thump") == 0 and _count("crash") == 0 and _count("pop") == 0)
	var idle_pitch := engine.pitch_scale
	var off := engine.bands.size()  # The off-throttle loops follow the others.
	var has_turbo := _car.spec.turbo_share > 0.0
	_check("road is silent at a standstill", _sound._loops.gravel_roll.volume_linear < 0.02)

	_car.throttle = 1.0
	var top_pitch := 0.0
	for i in 25:
		await _wait(0.1)
		top_pitch = maxf(top_pitch, engine.pitch_scale)
	_check("engine note rises with the revs (%.2f to %.2f)" % [idle_pitch, top_pitch], top_pitch > idle_pitch * 4.0)
	_check("on-throttle sound is used", _loudest(0) > _loudest(off) + 12.0)
	await _wait(2.5)
	_check("gear shifts click (%d)" % _count("shift"), _count("shift") >= 2)
	_check("turbo whistles, if there is one", (_sound._loops.turbo.volume_linear > 0.05) == has_turbo)
	_check("stones hit the floor (%d)" % _count("stone"), _count("stone") > 5)
	_check("road gets louder with speed", _sound._loops.gravel_roll.volume_linear > 0.3)

	var pops := _count("pop")
	var blows := _count("blowoff")
	_car.throttle = 0.0
	await _wait(1.2)
	_check("lifting off dumps the turbo, if there is one", (_count("blowoff") > blows) == has_turbo)
	_check("lifting off pops the exhaust (%d)" % (_count("pop") - pops), _count("pop") > pops)
	_check("off-throttle sound is used", _loudest(off) > _loudest(0) + 12.0)
	_check("normal driving is not a crash", _count("crash") == 0)

	_car.steer = 0.8
	_car.handbrake = 1.0
	await _wait(0.8)
	_check("sliding can be heard (%.2f)" % _sound._loops.gravel_slide.volume_linear, _sound._loops.gravel_slide.volume_linear > 0.15)
	_car.steer = 0.0
	_car.handbrake = 0.0
	_car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	_car.linear_velocity = Vector3(0, 0, -18)
	await _wait(0.9)

	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(30, 8, 1)
	wall.add_child(shape)
	add_child(wall)
	wall.global_transform = Transform3D(_car.global_basis, _car.global_position - _car.global_basis.z * 14.0)
	await _wait(1.5)
	_check("hitting a wall crashes (%d)" % _count("crash"), _count("crash") >= 1)

	var thumps := _count("thump")
	_car.place(Transform3D(Basis.IDENTITY, Vector3(60, 0.02, 60)))
	await _wait(1.2)
	_check("resetting the car makes no knock", _count("thump") == thumps)
	_car.linear_velocity = Vector3(0, 6.5, -12)
	await _wait(2.2)
	_check("landing a jump thumps", _count("thump") > thumps)

	_car.gearbox.set_mode(Gearbox.Mode.MANUAL_CLUTCH)
	_car.gearbox.shift(1)
	await _wait(0.1)
	_check("shifting without the clutch grinds", _count("grind") == 1)
	_car.drivetrain.running = false
	_car.clutch = 1.0
	_car.brake = 1.0
	await _wait(3.0)
	_check("a stalled engine goes quiet (%.0f dB)" % _loudest(off), _loudest(off) < -25.0 and _loudest(0) < -25.0)
	_car.gearbox.start_engine()
	await _wait(0.1)
	_check("the starter is heard", _count("starter") == 1)

	SoundBuses.set_inside(true)
	var inside_cut := SoundBuses._muffle.cutoff_hz
	SoundBuses.set_inside(false)
	_check("engine is muffled inside the car", inside_cut < SoundBuses._muffle.cutoff_hz * 0.5)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _count(shot: String) -> int:
	return _sound.played.get(shot, 0)


## Loudest of the eight engine loops starting at an index, in dB.
func _loudest(first: int) -> float:
	var best := -INF
	for i in range(first, first + _sound._engine.bands.size()):
		best = maxf(best, _sound._engine._mix.get_sync_stream_volume(i))
	return best


func _wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
