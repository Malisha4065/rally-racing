extends Node3D
## Checks the tracks that tyres leave.
## Run: godot --headless --fixed-fps 120 --path . res://tests/marks_test.tscn

var _failures := 0
var _surface := Surface.Type.GRAVEL
var _car: Car
var _marks: TyreMarks


func _ready() -> void:
	for type in Surface.DATA.size():
		if not TyreMarks.LOOKS.has(type):
			_check("%s has a look" % Surface.DATA[type].name, false)
	add_child(TestArea.new())
	_car = Car.new()
	_car.surface_lookup = func(_p: Vector3) -> int: return _surface
	add_child(_car)
	_marks = TyreMarks.new(_car, null, DirectionalLight3D.new())
	add_child(_marks)
	_car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _wait(1.0)
	_check("a parked car leaves no track", _marks.pieces_made == 0)

	var gravel := await _drive(Surface.Type.GRAVEL)
	# Four wheels over 40 m. A piece may be longer than PIECE at speed.
	_check("rolling on gravel leaves one (%d pieces)" % gravel, gravel > 200 and gravel < 4 * 40 / TyreMarks.PIECE + 8)
	var tarmac := await _drive(Surface.Type.TARMAC)
	_check("rolling on tarmac does not (%d pieces, rubber slides %.2f m/s)" % [tarmac, _car.wheels[2].skid.length()], tarmac < 12)
	_check("sliding on tarmac does", await _drive(Surface.Type.TARMAC, 1.0) > 40)

	var before := _marks.pieces_made
	_car.place(Transform3D(Basis.IDENTITY, Vector3(3, 0.05, 0)))
	_surface = Surface.Type.SNOW
	await _wait(0.5)
	_check("a reset draws no line across the country", _marks.pieces_made - before < 4)
	for i in 14:
		await _drive(Surface.Type.SNOW)
	_check("the oldest tracks make room for new ones", _marks.pieces_made > TyreMarks.MOST and _marks._next < TyreMarks.MOST)
	_marks.clear()
	_check("a new run starts on a clean road", _marks._next == 0)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Pieces made in two seconds from 72 km/h.
func _drive(type: Surface.Type, handbrake := 0.0) -> int:
	_surface = type
	_car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _wait(0.3)
	_car.linear_velocity = Vector3.FORWARD * 20.0
	for wheel in _car.wheels:
		wheel.spin = 20.0 / _car.spec.wheel_radius
	_car.clutch = 1.0  # First gear would brake the wheels until they slide.
	await _wait(0.5)  # Until the sudden start is over.
	_car.handbrake = handbrake
	var before := _marks.pieces_made
	await _wait(1.9)
	_car.handbrake = 0.0
	return _marks.pieces_made - before


func _wait(seconds: float) -> void:
	for i in roundi(seconds * 120.0):
		await get_tree().physics_frame


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
