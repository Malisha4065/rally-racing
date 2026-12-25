extends Node3D
## Entry point: loads a stage, places the car and runs the camera and HUD.

signal loaded

var stage: Stage
var car: Car
var camera: CarCamera
var is_loaded := false


func _ready() -> void:
	add_child(DaySky.new())
	stage = Stage.new(StageDef.new())
	add_child(stage)
	car = Car.new()
	car.surface_lookup = stage.path.surface_at
	car.freeze = true
	add_child(car)
	car.place(stage.start_pose())
	camera = CarCamera.new(car)
	add_child(camera)
	camera.make_current()
	camera.snap()
	add_child(Hud.new(car, stage))
	await stage.load_around(stage.path.start_distance())
	car.freeze = false
	car.place(stage.start_pose())
	add_child(PlayerDriver.new(car))
	is_loaded = true
	loaded.emit()


func _process(_dt: float) -> void:
	if not is_loaded:
		return
	stage.stream(car.global_position)
	if car.global_position.y < stage.path.natural_height(car.global_position.x, car.global_position.z) - 40.0:
		reset_car()


func reset_car() -> void:
	car.place(stage.pose_at(stage.progress))
	camera.snap()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit()
	elif event.is_action_pressed("reset_car") and is_loaded:
		reset_car()
