extends Node
## Lets the autopilot drive the real game, then saves pictures and frame times.
## Run: godot --path . res://tests/screenshot.tscn -- <folder> <start m> [views] [preset 0-3] [codriver mode 0-3] [stage id] [car]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var game: Node = load("res://scenes/main.tscn").instantiate()
	game.autostart = true
	if args.size() > 5:
		game.stage_def = StageDef.find(args[5])
	if args.size() > 6:
		game.car_spec = CarSpec.find(args[6])
	add_child(game)
	var started := Time.get_ticks_msec()
	if args.size() > 3:
		game.set_quality(int(args[3]))
	await game.loaded
	if args.size() > 4:
		game.codriver.mode = int(args[4])
	print("loaded in %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	var from := float(args[1])
	game.is_loaded = false
	game.car.freeze = true
	await game.stage.load_around(from)
	game.car.freeze = false
	game.is_loaded = true
	game.car.place(game.stage.pose_at(from))
	game.camera.snap()
	game.codriver.restart(game.stage.progress)
	game.run.begin_rolling(game.stage.progress)
	game.get_children().filter(func(n: Node) -> bool: return n is PlayerDriver)[0].queue_free()
	game.add_child(Autopilot.new(game.car, game.stage.path))

	var views := (args[2] if args.size() > 2 else "3,0").split(",")
	var frames := PackedFloat32Array()
	for view in views:
		game.camera.set_view(int(view))
		var time := 0.0
		while time < 3.5:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			time += dt
			frames.append(dt * 1000.0)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/shot_%s_%s.png" % [args[0], args[1], view])
	frames.sort()
	print("fps average %.0f, worst 1%% frame %.1f ms, longest %.1f ms, tiles %d, triangles %d" % [
		1000.0 * frames.size() / Array(frames).reduce(func(a, b): return a + b),
		frames[int(frames.size() * 0.99)], frames[-1], game.stage.terrain.tile_count(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
