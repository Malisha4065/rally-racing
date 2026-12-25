extends Node
## Lets the autopilot drive the real game and records what is heard, with the
## car and the codriver also saved on their own for judging the balance.
## Run: tests/show.sh record <folder> <start m> [view 0-3] [seconds]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.autostart = true
	add_child(game)
	await game.loaded
	var from := float(args[1])
	game.is_loaded = false
	game.car.freeze = true
	await game.stage.load_around(from)
	game.car.freeze = false
	game.is_loaded = true
	game.car.place(game.stage.pose_at(from))
	game.codriver.restart(game.stage.progress)
	game.run.begin_rolling(game.stage.progress)
	game.camera.set_view(int(args[2]) if args.size() > 2 else 0)
	game.camera.snap()
	game.get_children().filter(func(n: Node) -> bool: return n is PlayerDriver)[0].queue_free()
	var pilot := Autopilot.new(game.car, game.stage.path)
	pilot.pace = 0.95
	game.add_child(pilot)
	var recorders := {}
	for bus: String in ["Master", "Car", "Codriver"]:
		recorders[bus] = AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), recorders[bus])
	for bus: String in recorders:
		recorders[bus].set_recording_active(true)
	await get_tree().create_timer(float(args[3]) if args.size() > 3 else 15.0).timeout
	for bus: String in recorders:
		recorders[bus].set_recording_active(false)
		recorders[bus].get_recording().save_to_wav("%s/%s_%s.wav" % [args[0], bus.to_lower(), args[2] if args.size() > 2 else "0"])
	print("played ", game.sound.played, ", fps ", Engine.get_frames_per_second())
	get_tree().quit()
