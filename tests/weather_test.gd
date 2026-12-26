extends Node3D
## Checks the snowfall, the wind and the sounds of the mountain pass.
## Run: godot --headless --fixed-fps 120 --path . res://tests/weather_test.tscn

var _failures := 0
var _stage: Stage
var _car: Car
var _sound: CarSound
var _weather: SnowWeather


func _ready() -> void:
	_stage = Stage.new(StageDef.find("varnholt_pass"))
	add_child(_stage)
	_car = Car.new()
	_stage.prepare(_car)
	add_child(_car)
	_sound = CarSound.new(_car)
	add_child(_sound)
	var sky := DaySky.new(StageDef.Biome.WINTER)
	add_child(sky)
	var camera := Camera3D.new()
	_car.add_child(camera)
	camera.make_current()
	_weather = SnowWeather.new(_stage.path, _car, _stage.ground, sky.environment)
	_stage.add_child(_weather)
	var gallery := _stage.path.plan.gallery

	await _visit(900.0)
	var calm := _weather.wind
	var light := _weather.snowfall
	_check("light snow and little wind in the valley (%.2f, %.2f)" % [light, calm], light > 0.2 and light < 0.6 and calm < 0.2)
	var air := sky.environment.fog_density
	_check("snow crunches under the tyres (%.2f)" % _loud("snow_roll"), _loud("snow_roll") > 0.2)
	_check("and gravel is not heard (%.2f)" % _loud("gravel_roll"), _loud("gravel_roll") < 0.05)
	_check("no stones fly up", not "stone" in _sound.played)

	await _visit(6500.0)
	_check("thick snow and a gale at the summit (%.2f, %.2f)" % [_weather.snowfall, _weather.wind],
			_weather.snowfall > 0.85 and _weather.wind > 0.85)
	_check("you see less far there", sky.environment.fog_density > air * 1.5)

	await _visit(lerpf(gallery.x, gallery.y, 0.4))
	_check("none of it falls in the gallery", _weather.in_gallery > 0.95
			and _weather._snow.get_shader_parameter("amount") < 0.05)
	_check("water hisses under the tyres (%.2f)" % _loud("wet_roll"), _loud("wet_roll") > 0.2)

	var patch := _stage.path.ice_patches[0]
	for longer in _stage.path.ice_patches:
		patch = longer if longer.y - longer.x > patch.y - patch.x else patch
	await _visit(patch.x + 4.0, 0.35)
	_check("studs tick on ice (%.2f)" % _loud("ice_roll"), _loud("ice_roll") > 0.15)

	_car.in_snow = 1.0
	_car.linear_velocity = _car.linear_velocity.normalized() * 18.0
	for i in 30:
		_car.in_snow = 1.0
		_sound._process(1.0 / 60.0)
	_check("a snowbank can be heard (%.2f)" % _loud("snow_slide"), _loud("snow_slide") > 0.4)
	print("RESULT: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)


## Rolls along the road there at 65 km/h until everything has settled.
func _visit(distance: float, seconds := 3.0) -> void:
	await _stage.load_around(distance)
	for i in ceili(seconds / 0.5):
		# Put back twice a second, so it stays near the place.
		_car.place(_stage.pose_at(distance))
		_car.linear_velocity = -_car.global_basis.z * 18.0
		for wheel in _car.wheels:
			wheel.spin = 18.0 / _car.spec.wheel_radius
		for frame in 60:
			await get_tree().physics_frame
			_sound._process(1.0 / 120.0)


func _loud(loop: String) -> float:
	return _sound._loops[loop].volume_linear


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
	print("  ok   " if ok else "  FAIL ", what)
