extends Node3D
## Photographs a parked car from several sides.
## Run: tests/show.sh showroom <folder> [dirt 0-1] [crashed]

const SHOTS := {  ## name: [camera, target, field of view]
	"front": [Vector3(-3.3, 1.35, -4.0), Vector3(0, 0.62, -0.2), 38.0],
	"rear": [Vector3(3.4, 1.7, 4.0), Vector3(0, 0.68, 0.2), 38.0],
	"side": [Vector3(6.4, 0.95, 0.0), Vector3(0, 0.70, 0.0), 40.0],
	"cockpit": [Vector3(-0.36, 1.135, 0.35), Vector3(-0.36, 1.05, -1.0), 70.0],
	"wheel": [Vector3(-2.2, 0.55, -1.9), Vector3(-0.8, 0.4, -1.2), 40.0],
	"hands": [Vector3(-0.36, 1.12, 0.30), Vector3(-0.36, 0.74, -0.30), 62.0],
	"grip": [Vector3(0.10, 1.05, 0.10), Vector3(-0.34, 0.80, -0.16), 50.0],
	"crew": [Vector3(0.0, 1.22, -0.62), Vector3(0.0, 0.80, 0.40), 88.0],
	"cabin": [Vector3(0.0, 1.20, 1.25), Vector3(0.0, 0.85, -0.6), 78.0],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var sky := DaySky.new(StageDef.Biome.FOREST, 150.0)
	add_child(sky)
	sky.environment.ssao_enabled = true
	get_viewport().msaa_3d = Viewport.MSAA_4X
	add_child(TestArea.new())
	var car := Car.new()
	add_child(car)
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	car.model.dirt = float(args[1]) if args.size() > 1 else 0.0
	car.model._show_dirt()
	car.throttle = 0.0
	if args.size() > 2:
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
	for shot: String in SHOTS:
		camera.position = SHOTS[shot][0]
		camera.look_at(SHOTS[shot][1])
		camera.fov = SHOTS[shot][2]
		car.steer = -0.25 if shot in ["front", "cockpit"] else 0.0
		car.model.set_inside(shot not in ["front", "rear", "side", "crew"])
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/car_%s.png" % [args[0], shot])
	print("saved")
	get_tree().quit()
