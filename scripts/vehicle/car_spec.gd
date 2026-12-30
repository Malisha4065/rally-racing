class_name CarSpec
extends Resource
## Everything that makes one car drive differently from another.
## Positions are in metres in car space: -Z is forward, Y = 0 is the ground.

@export var display_name := "Norrvik Skarn"
@export var about := "Turbo rally car, light and quick on gravel and snow"
@export var number := "40"
## Name of the files in assets/models and assets/textures.
@export var model := "skarn"
## The sheet of labels, plates and tyre names in assets/textures.
@export var labels := "car_labels"

@export_group("Body")
@export var mass := 1300.0
@export var centre_of_mass := Vector3(0.0, 0.46, -0.06)
@export var body_size := Vector3(1.82, 1.38, 4.1)
@export var drag_area := 0.85
@export var downforce_area := 0.55
## Mud and dust reach this high up the sides.
@export var dirt_height := 0.95

@export_group("Wheels")
@export var wheelbase := 2.56
@export var track := 1.58
@export var wheel_radius := 0.325
@export var wheel_width := 0.2
@export var rim_radius := 0.178
## How far the spokes stand out from the middle of the wheel.
@export var rim_face := 0.077
@export var rim_color := Color(0.84, 0.84, 0.82)
@export var wheel_inertia := 1.25
@export var max_steer_degrees := 36.0
## Surface.Type -> times the usual grip and rolling resistance on it.
@export var tyre_grip := {}
@export var tyre_drag := {}

@export_group("Suspension")
@export var spring_rate := 42000.0
@export var damping_bump := 3000.0
@export var damping_rebound := 4600.0
@export var travel := 0.27
@export var anti_roll_front := 9000.0
@export var anti_roll_rear := 11000.0
## How much the body leans and dives for the eye: 1 = like the first car.
@export var sway := 1.0

@export_group("Engine")
## x = rpm, y = full-boost torque in Nm.
@export var torque_curve: PackedVector2Array = [
	Vector2(0, 90), Vector2(1000, 160), Vector2(2000, 270), Vector2(3000, 400),
	Vector2(3500, 425), Vector2(4500, 425), Vector2(5000, 413), Vector2(6000, 345),
	Vector2(7000, 280), Vector2(7500, 220), Vector2(8200, 120),
]
@export var idle_rpm := 1000.0
@export var redline_rpm := 7400.0
@export var engine_inertia := 0.16
@export var engine_braking := 55.0
## Share of torque that needs boost. 0 = naturally aspirated.
@export var turbo_share := 0.42
@export var turbo_lag := 0.32
## Sound of the engine: the start of its file names in assets/sound.
@export var engine_sound := "engine"

@export_group("Transmission")
@export var gears: PackedFloat32Array = [3.0, 2.13, 1.6, 1.244, 0.993]
@export var reverse_gear := 2.9
@export var final_drive := 4.5
@export var shift_time := 0.11
@export var clutch_torque := 900.0
## Share of drive torque sent to the front axle: 1 = FWD, 0 = RWD.
@export var front_drive := 0.5
## How strongly the differentials resist wheels spinning at different speeds.
@export var diff_lock := 0.45
@export var diff_preload := 60.0

@export_group("Brakes")
@export var brake_torque := 5200.0
@export var brake_front_bias := 0.6
@export var handbrake_torque := 3200.0

@export_group("Cabin and cameras")
## Where the crew and their controls sit, compared with the first car.
@export var cabin := Vector3.ZERO
@export var bonnet_view := Vector3(0.0, 1.12, -0.75)
@export var bumper_view := Vector3(0.0, 0.55, -2.15)
## How much further away and higher the outside views are.
@export var view_scale := 1.0
## Boxes that stand in for the dashboard and seats in the sun: centre, size.
@export var shades: Array[PackedVector3Array] = [
	[Vector3(0.0, 0.93, -0.66), Vector3(1.50, 0.03, 0.36)],
	[Vector3(0.0, 0.70, -0.52), Vector3(1.50, 0.42, 0.03)],
	[Vector3(-0.36, 0.78, 0.54), Vector3(0.46, 0.80, 0.03)],
	[Vector3(0.36, 0.78, 0.54), Vector3(0.46, 0.80, 0.03)],
]
## The rear screen as the inside mirror shows it: how far back, bottom, top,
## and half its width at the bottom and top.
@export var rear_screen := Vector3(1.72, 1.02, 1.30)
@export var rear_screen_half := Vector2(0.60, 0.44)
@export var mirror_facing := Vector3(-0.374, -0.100, 1.0)


## The most the engine gives, in metric horsepower.
func horsepower() -> float:
	var most := 0.0
	for point in torque_curve:
		most = maxf(most, point.y * point.x * TAU / 60.0 / 735.5)
	return most


## Every car in the game.
static func all() -> Array[CarSpec]:
	return [CarSpec.new(), bastion()]


## The car with that model name, or the first one.
static func find(wanted: String) -> CarSpec:
	for spec in all():
		if spec.model == wanted:
			return spec
	return all()[0]


## A short, tall 4x4 rebuilt for rallies across open country. Heavy, but it
## floats over sand and shrugs off bumps that would stop the Skarn.
static func bastion() -> CarSpec:
	var spec := CarSpec.new()
	spec.display_name = "Kordell Bastion"
	spec.about = "Modified V8 off-roader, tall and strong on sand"
	spec.model = "bastion"
	spec.labels = "bastion_labels"
	spec.number = "27"
	spec.mass = 1950.0
	spec.sway = 1.3
	spec.centre_of_mass = Vector3(0.0, 0.66, -0.05)
	spec.body_size = Vector3(1.94, 1.95, 4.1)
	spec.drag_area = 1.35
	spec.downforce_area = 0.1
	spec.dirt_height = 1.35

	spec.wheelbase = 2.60
	spec.track = 1.70
	spec.wheel_radius = 0.42
	spec.wheel_width = 0.28
	spec.rim_radius = 0.186
	spec.rim_face = 0.064
	spec.rim_color = Color(0.46, 0.36, 0.25)
	spec.wheel_inertia = 3.4
	spec.max_steer_degrees = 35.0
	spec.tyre_grip = {
		Surface.Type.TARMAC: 0.86, Surface.Type.GRAVEL: 0.98, Surface.Type.GRASS: 1.12,
		Surface.Type.SAND: 1.20, Surface.Type.PACKED_SAND: 1.08, Surface.Type.MUD: 1.25,
		Surface.Type.SNOW: 0.94, Surface.Type.PACKED_SNOW: 0.94, Surface.Type.WET_TARMAC: 0.88,
	}
	spec.tyre_drag = {Surface.Type.SAND: 0.55, Surface.Type.PACKED_SAND: 0.7, Surface.Type.GRASS: 0.7, Surface.Type.MUD: 0.7, Surface.Type.SNOW: 0.6}

	spec.spring_rate = 45000.0
	spec.damping_bump = 3700.0
	spec.damping_rebound = 5700.0
	spec.travel = 0.38
	spec.anti_roll_front = 13000.0
	spec.anti_roll_rear = 10000.0

	spec.torque_curve = [
		Vector2(0, 160), Vector2(800, 290), Vector2(1500, 390), Vector2(2500, 465), Vector2(3500, 500),
		Vector2(4300, 495), Vector2(5200, 455), Vector2(6000, 390), Vector2(6500, 310), Vector2(7000, 180),
	]
	spec.idle_rpm = 800.0
	spec.redline_rpm = 6200.0
	spec.engine_inertia = 0.27
	spec.engine_braking = 85.0
	spec.turbo_share = 0.0
	spec.engine_sound = "v8"

	spec.gears = [3.05, 2.05, 1.52, 1.19, 0.96]
	spec.reverse_gear = 3.0
	spec.final_drive = 5.3
	spec.shift_time = 0.14
	spec.clutch_torque = 1200.0
	spec.front_drive = 0.42
	spec.diff_lock = 0.6
	spec.diff_preload = 110.0
	spec.brake_torque = 9200.0
	spec.brake_front_bias = 0.58
	spec.handbrake_torque = 6200.0

	spec.cabin = Vector3(0.0, 0.42, 0.0)
	spec.bonnet_view = Vector3(0.0, 1.52, -0.80)
	spec.bumper_view = Vector3(0.0, 0.85, -2.25)
	spec.view_scale = 1.18
	spec.shades = [
		[Vector3(0.0, 1.300, -0.60), Vector3(1.50, 0.03, 0.22)],
		[Vector3(0.0, 1.12, -0.50), Vector3(1.50, 0.40, 0.03)],
		[Vector3(-0.36, 1.20, 0.54), Vector3(0.46, 0.80, 0.03)],
		[Vector3(0.36, 1.20, 0.54), Vector3(0.46, 0.80, 0.03)],
	]
	spec.rear_screen = Vector3(1.91, 1.42, 1.80)
	spec.rear_screen_half = Vector2(0.54, 0.51)
	spec.mirror_facing = Vector3(-0.268, -0.167, 1.0)
	return spec
