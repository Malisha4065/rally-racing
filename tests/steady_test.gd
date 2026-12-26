extends Node
## Checks when the picture gets fewer pixels to keep the game smooth.
## Run: godot --headless --path . res://tests/steady_test.tscn

const WANTED := 1.0 / 60.0

var _failures := 0


func _ready() -> void:
	var steady := SteadyRate.new()
	steady.on = true
	_drive(steady, 60.0, WANTED, 0.015)
	_check("a smooth game is left alone", steady.step == 0)
	_drive(steady, 60.0, WANTED * 1.4, 0.004)
	_check("so is one held up by something else than the graphics", steady.step == 0)
	_drive(steady, 3.0, WANTED * 1.4, 0.020)
	_check("and one that is slow for a moment", steady.step == 0)
	_drive(steady, SteadyRate.WATCH, WANTED * 1.4, 0.020)
	_check("a slow chip gets fewer pixels", steady.step == 1 and steady.share(720.0) < 0.9)
	_drive(steady, 120.0, WANTED * 1.4, 0.020)
	_check("down to a limit", steady.step == SteadyRate.SHARES.size() - 1 and steady.share(720.0) * 720.0 > 480.0)
	_check("which is still %d lines" % roundi(steady.share(500.0) * 500.0), steady.share(500.0) * 500.0 > 449.0)
	_check("and a coarse picture stays as it is", steady.share(450.0) == 1.0)
	var before := steady.step
	steady.new_run()
	_check("a new run starts a step sharper", steady.step == before - 1)
	steady.start_over()
	_check("another quality starts from the top", steady.share(720.0) == 1.0)
	steady.free()
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


func _drive(steady: SteadyRate, seconds: float, frame: float, gpu: float) -> void:
	for i in ceili(seconds / frame):
		steady.look(frame, gpu, WANTED)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
