class_name Autopilot
extends Node
## Drives a car along a stage. Used by tests and demos.

var car: Car
var path: StagePath
var pace := 0.8  ## Share of available grip it plans to use.
var distance := 0.0
var top_speed := 50.0  ## m/s


func _init(target: Car, stage_path: StagePath) -> void:
	car = target
	path = stage_path
	distance = path.start_distance()


func _physics_process(_dt: float) -> void:
	var at := car.global_position
	var place := path.locate(at.x, at.z)
	if place.x < 32.0:
		distance = place.y * StagePath.SPACING
	var speed := car.forward_speed()

	var target := path.sample(distance + 5.0 + maxf(speed, 0.0) * 0.55)
	var local := car.global_transform.affine_inverse() * target
	var angle := atan2(local.x, -local.z)
	car.steer = clampf(angle * 1.25 / deg_to_rad(car.spec.max_steer_degrees), -1.0, 1.0)

	# Fastest speed now that still allows braking for every bend ahead.
	var allowed := top_speed
	var ahead := 0.0
	while ahead < 170.0:
		var grip := car.grip_on(path.road_surface(distance + ahead)) * 9.8 * pace
		var curvature := absf(path.value_at(path.curvatures, distance + ahead))
		# The car gets light over a crest and holds the road less.
		var crest := maxf(_crest(distance + ahead), 0.0)
		var corner_speed := sqrt(grip / maxf(curvature + grip / 9.8 * crest * smoothstep(0.002, 0.006, curvature), 0.0025))
		allowed = minf(allowed, sqrt(corner_speed * corner_speed + 2.0 * grip * 0.6 * ahead))
		ahead += 4.0
	var error := allowed - speed
	car.throttle = clampf(error * 0.35, 0.0, 1.0)
	car.brake = clampf(-error * 0.3 - 0.1, 0.0, 1.0) if speed > 2.0 else 0.0


## How sharply the road curves over a hill, in 1/m. Below zero in a dip.
func _crest(at: float) -> float:
	const REACH := 9.0
	return (2.0 * path.sample(at).y - path.sample(at - REACH).y - path.sample(at + REACH).y) / (REACH * REACH)
