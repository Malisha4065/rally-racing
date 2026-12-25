extends Node
## Runs the game for a while with the throttle held, then saves a picture.
## Run: godot --path . res://tests/screenshot.tscn -- <seconds> <view 0-3> <file>


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.camera.view = int(args[1])
	Input.action_press("throttle", 0.6)
	await get_tree().create_timer(float(args[0])).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args[2])
	print("fps ", Engine.get_frames_per_second())
	get_tree().quit()
