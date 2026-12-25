extends Node3D
## Entry point: sets up the sky and sun.


func _ready() -> void:
	add_child(DaySky.new())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit()
