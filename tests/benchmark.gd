extends Node
## Times the graphics card with parts of the picture switched off, one by one.
## Run: godot --path . res://tests/benchmark.tscn -- [start m] [preset 0-3 for a breakdown] [stage id] [view 0-3]

var _game: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_game = load("res://scenes/main.tscn").instantiate()
	_game.autostart = true
	if args.size() > 2:
		_game.stage_def = StageDef.find(args[2])
	add_child(_game)
	Engine.max_fps = 0
	await _game.loaded
	_game.is_loaded = false
	_game.car.freeze = true
	var from := float(args[0]) if args else 1500.0
	await _game.stage.load_around(from)
	_game.car.place(_game.stage.pose_at(from))
	if args.size() > 3:
		_game.camera.set_view(int(args[3]))
	_game.camera.snap()
	for i in 90:
		_game.stage.stream(_game.car.global_position)
		await get_tree().process_frame
	var view := get_viewport()
	var env: Environment
	var sun: DirectionalLight3D
	for child in _game.get_children():
		if child is DaySky:
			env = child.environment
			sun = child.sun
	var forest: Forest = _game.stage.forest
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	if args.size() < 2:
		for level: int in [1, 0, 1, 2]:
			await _use(level)
			await _time(Quality.NAMES[level])
		get_tree().quit()
		return
	await _use(int(args[1]))
	await _time("everything on")
	if env.ssao_enabled:
		env.ssao_enabled = false
		await _time("no ambient occlusion")
		env.ssao_enabled = true
	env.glow_enabled = false
	await _time("no glow")
	env.glow_enabled = true
	if view.msaa_3d != Viewport.MSAA_DISABLED:
		var msaa := view.msaa_3d
		view.msaa_3d = Viewport.MSAA_DISABLED
		await _time("no MSAA")
		view.msaa_3d = msaa
	for part: Node3D in [_game.stage.terrain, _game.stage.road]:
		part.visible = false
		await _time("no " + ("terrain" if part is Terrain else "road"))
		part.visible = true
	for part: Node in _game.stage.get_children():
		if part is PassBuildings or part is SnowWeather or part is StageMarkers:
			part.visible = false
			await _time("no " + part.get_script().get_global_name())
			part.visible = true
	_game.car.visible = false
	await _time("no car")
	_game.car.visible = true
	sun.shadow_enabled = false
	await _time("no shadows")
	sun.shadow_enabled = true
	for part: String in ["_plants", "_near", "_mid", "_tiles"]:
		var nodes: Array = forest.get(part).values().map(func(v: Variant) -> Node3D: return v if v is Node3D else v.node)
		nodes = nodes.filter(func(n: Node3D) -> bool: return n != null)
		for node: Node3D in nodes:
			node.visible = false
		await _time("without forest" + part)
		for node: Node3D in nodes:
			node.visible = true
	var scale_ := view.scaling_3d_scale
	view.scaling_3d_scale = scale_ * 0.7
	await _time("70% of that resolution")
	forest.visible = false
	_game.stage.terrain.visible = false
	_game.stage.road.visible = false
	await _time("empty scene")
	view.scaling_3d_scale = scale_
	get_tree().quit()


func _use(level: int) -> void:
	_game.set_quality(level)
	for i in 60:
		_game.stage.stream(_game.car.global_position)
		await get_tree().process_frame


func _time(what: String) -> void:
	for i in 12:
		await get_tree().process_frame
	var gpu := 0.0
	var cpu := 0.0
	for i in 30:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
	print("%-26s gpu %5.1f ms  cpu %4.1f ms  draws %d  triangles %dk" % [what, gpu / 30.0, cpu / 30.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
