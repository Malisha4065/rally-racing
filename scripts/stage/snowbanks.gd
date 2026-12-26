class_name Snowbanks
extends Node
## Lets a car lean on the soft snow beside the road. A light touch pushes it
## back; a hard one drags at that corner and pulls the car in.

const STIFFNESS := 9.0  ## 1/s2 for each metre a corner is in the snow.
const CUSHION := 2.4  ## 1/s, how strongly the snow slows sideways movement.
const DRAG := 0.42  ## 1/s along the road, when a corner is all the way in.
const STARTS := 0.55  ## Metres from the edge of the road.
const THICK := 2.4  ## Beyond this the car has broken through.

var _car: Car
var _path: StagePath
var _corners: Array[Vector3] = []


func _init(car: Car, path: StagePath) -> void:
	_car = car
	_path = path
	var size := car.spec.body_size
	for z: float in [-0.46, 0.46]:
		for x: float in [-0.5, 0.5]:
			_corners.append(Vector3(size.x * x, 0.25, size.z * z))


func _physics_process(_dt: float) -> void:
	_car.in_snow = 0.0
	var at := _car.global_position
	if _path.locate(at.x, at.z).x > _path.def.half_width + 6.0:
		return
	for corner in _corners:
		_press(_car.global_transform * corner)


func _press(at: Vector3) -> void:
	var place := _path.locate(at.x, at.z)
	var into := place.x - _path.def.half_width - STARTS
	if into <= 0.0 or into > THICK + 1.0:
		return
	var distance := place.y * StagePath.SPACING
	var side := 1 if place.z > 0.0 else -1
	var height := _path.snowbank(distance, side)
	# A corner that is in the air above the bank does not touch it.
	var above := at.y - 0.25 - _path.value_at_height(distance)
	var hold := clampf((height + 0.15 - above) / 0.4, 0.0, 1.0) * minf(height, 1.0)
	hold *= 1.0 - smoothstep(THICK - 0.6, THICK + 1.0, into)
	if hold <= 0.0:
		return
	var soft := smoothstep(0.0, 1.3, into)
	if soft * hold > _car.in_snow:
		_car.in_snow = soft * hold
		_car.snow_side = _car.global_transform.affine_inverse() * at
	var heading := _path.value_at(_path.headings, distance)
	var outward := Vector3(cos(heading), 0.0, sin(heading)) * side
	var arm := at - _car.global_position
	var velocity := _car.linear_velocity + _car.angular_velocity.cross(arm)
	var closing := velocity.dot(outward)
	var push := STIFFNESS * minf(into, 1.6) + CUSHION * maxf(closing, 0.0) * minf(into * 2.0, 1.0)
	var along := velocity - outward * closing
	along.y = 0.0
	var force := -outward * push - along * DRAG * soft
	# At the height of the centre of mass, so that it does not tip the car over.
	arm.y = (_car.global_basis * _car.center_of_mass).y
	_car.apply_force(force.limit_length(28.0) * hold * _car.mass, arm)
