extends Node3D
## Photographs a parked car from several sides.
## Run: tests/show.sh showroom <folder> [dirt 0-1] [crashed 0/1] [car] [shots]

const SHOTS := {  ## name: [camera, target, field of view]
	"front": [Vector3(-3.3, 1.35, -4.0), Vector3(0, 0.62, -0.2), 38.0],
	"rear": [Vector3(3.4, 1.7, 4.0), Vector3(0, 0.68, 0.2), 38.0],
	"side": [Vector3(6.4, 0.95, 0.0), Vector3(0, 0.70, 0.0), 40.0],
	"cockpit": [Vector3(-0.36, 1.135, 0.35), Vector3(-0.36, 1.05, -1.0), 70.0],
	"wheel": [Vector3(-2.2, 0.55, -1.9), Vector3(-0.8, 0.4, -1.2), 40.0],
	"hands": [Vector3(-0.36, 1.12, 0.30), Vector3(-0.36, 0.74, -0.30), 62.0],
	"grip": [Vector3(0.10, 1.05, 0.10), Vector3(-0.34, 0.80, -0.16), 50.0],
	"crew": [Vector3(0.0, 1.22, -0.62), Vector3(0.0, 0.80, 0.40), 88.0],
	"low": [Vector3(-3.6, 0.35, -3.0), Vector3(0, 0.60, 0.0), 38.0],
	"back": [Vector3(-3.0, 1.5, 4.3), Vector3(0, 0.75, 0.3), 38.0],
	"dash": [Vector3(0.0, 1.22, 0.35), Vector3(0.05, 0.86, -0.50), 72.0],
	"cabin": [Vector3(0.0, 1.20, 1.25), Vector3(0.0, 0.85, -0.6), 78.0],
}

const INSIDE := ["cockpit", "hands", "grip", "crew", "cabin", "dash"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var sky := DaySky.new(StageDef.Biome.FOREST, 150.0)
	add_child(sky)
	sky.environment.ssao_enabled = true
	get_viewport().msaa_3d = Viewport.MSAA_4X
	add_child(TestArea.new())
	var car := Car.new(CarSpec.find(args[3] if args.size() > 3 else ""))
	add_child(car)
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	car.model.dirt = float(args[1]) if args.size() > 1 else 0.0
	car.model._show_dirt()
	car.throttle = 0.0
	if args.size() > 2 and args[2] == "1":
		car.damage.take(Vector3(-0.55, 0.6, -2.0), Vector3(0.2, 0, 1).normalized(), 15.0)
		car.damage.take(Vector3(0.9, 0.65, 0.9), Vector3(-1, 0, 0.1).normalized(), 9.0)
		car.damage.take(Vector3(-0.85, 0.9, -0.5), Vector3(1, 0, 0.2).normalized(), 8.0)
	car.model.set_inside(true)
	car.gearbox.set_mode(Gearbox.Mode.SEQUENTIAL)
	var camera := Camera3D.new()
	camera.near = 0.05
	add_child(camera)
	camera.make_current()
	await get_tree().create_timer(1.5).timeout
	var size := car.spec.view_scale
	var wanted := args[4].split(",") if args.size() > 4 else PackedStringArray(SHOTS.keys())
	for i in wanted.size():
		var shot := wanted[i]
		if ":" in shot:  # A view of one's own: x:y:z of the camera, then of what it looks at, then degrees.
			var own := shot.split_floats(":")
			shot = "own%d" % i
			camera.position = Vector3(own[0], own[1], own[2])
			camera.look_at(Vector3(own[3], own[4], own[5]))
			camera.fov = own[6]
			await _save(args[0], shot)
			continue
		# Outside views step back from a bigger car, inside ones move with its cabin.
		var is_inside := shot in INSIDE
		camera.position = SHOTS[shot][0] + car.spec.cabin if is_inside else SHOTS[shot][0] * size
		camera.look_at(SHOTS[shot][1] + car.spec.cabin if is_inside else SHOTS[shot][1] * size)
		camera.fov = SHOTS[shot][2]
		car.steer = -0.25 if shot in ["front", "cockpit"] else 0.0
		car.model.set_inside(is_inside and shot != "crew")
		await _save(args[0], shot)
	print("saved")
	get_tree().quit()


func _save(folder: String, shot: String) -> void:
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/car_%s.png" % [folder, shot])
