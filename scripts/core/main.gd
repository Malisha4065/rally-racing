extends Node3D
## Entry point: builds the world, the car and the camera.

var car: Car
var camera: CarCamera


func _ready() -> void:
	add_child(DaySky.new())
	add_child(TestArea.new())
	car = Car.new()
	add_child(car)
	add_child(PlayerDriver.new(car))
	camera = CarCamera.new(car)
	add_child(camera)
	camera.make_current()
	add_child(Hud.new(car))
	reset_car()


func reset_car() -> void:
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)))
	camera.snap()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit()
	elif event.is_action_pressed("reset_car"):
		reset_car()
