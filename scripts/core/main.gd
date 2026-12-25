extends Node3D
## Entry point: loads a stage, places the car and runs the camera and HUD.

signal loaded

var stage: Stage
var car: Car
var camera: CarCamera
var codriver: Codriver
var sound: CarSound
var is_loaded := false
var quality := Quality.saved()
var _sky := DaySky.new()
var _hud: Hud


func _ready() -> void:
	add_child(_sky)
	stage = Stage.new(StageDef.new())
	add_child(stage)
	set_quality(quality)
	car = Car.new()
	car.surface_lookup = stage.path.surface_at
	car.freeze = true
	add_child(car)
	car.place(stage.start_pose())
	camera = CarCamera.new(car)
	add_child(camera)
	camera.make_current()
	camera.set_view(CarCamera.View.COCKPIT)
	camera.snap()
	sound = CarSound.new(car)
	add_child(sound)
	codriver = Codriver.new(stage.path)
	codriver.load_settings()
	add_child(codriver)
	_hud = Hud.new(car, stage)
	_hud.add_child(NoteStrip.new(codriver))
	add_child(_hud)
	await stage.load_around(stage.path.start_distance())
	car.freeze = false
	car.place(stage.start_pose())
	add_child(PlayerDriver.new(car))
	is_loaded = true
	loaded.emit()


func _process(dt: float) -> void:
	if not is_loaded:
		return
	stage.stream(car.global_position)
	codriver.advance(stage.progress, car.linear_velocity.length(), dt)
	car.model.dash.stage_distance = stage.stage_distance()
	sound.set_inside(camera.view == CarCamera.View.COCKPIT)
	_hud.set_compact(camera.view == CarCamera.View.COCKPIT)
	if car.global_position.y < stage.path.natural_height(car.global_position.x, car.global_position.z) - 40.0:
		reset_car()


func set_quality(level: Quality.Level) -> void:
	quality = level
	Quality.apply(level, get_viewport(), _sky, stage.terrain, stage.forest)


func reset_car() -> void:
	car.place(stage.pose_at(stage.progress))
	camera.snap()
	codriver.restart(stage.progress)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit()
	elif event.is_action_pressed("quality"):
		set_quality((quality + 1) % Quality.Level.size() as Quality.Level)
		Quality.save(quality)
		_hud.show_message("Graphics: " + Quality.NAMES[quality])
	elif event.is_action_pressed("codriver_mode"):
		_hud.show_message(codriver.cycle_mode())
	elif event.is_action_pressed("codriver_timing"):
		_hud.show_message(codriver.cycle_timing())
	elif event.is_action_pressed("reset_car") and is_loaded:
		reset_car()
