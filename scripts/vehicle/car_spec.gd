class_name CarSpec
extends Resource
## Everything that makes one car drive differently from another.
## Positions are in metres in car space: -Z is forward, Y = 0 is the ground.

@export var display_name := "Norrvik Skarn"
## Name of the files in assets/models and assets/textures.
@export var model := "skarn"

@export_group("Body")
@export var mass := 1300.0
@export var centre_of_mass := Vector3(0.0, 0.46, -0.06)
@export var body_size := Vector3(1.82, 1.38, 4.1)
@export var drag_area := 0.85
@export var downforce_area := 0.55

@export_group("Wheels")
@export var wheelbase := 2.56
@export var track := 1.58
@export var wheel_radius := 0.325
@export var wheel_width := 0.2
@export var wheel_inertia := 1.25
@export var max_steer_degrees := 36.0

@export_group("Suspension")
@export var spring_rate := 42000.0
@export var damping_bump := 3000.0
@export var damping_rebound := 4600.0
@export var travel := 0.27
@export var anti_roll_front := 9000.0
@export var anti_roll_rear := 11000.0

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
