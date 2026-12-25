class_name CrewPose
extends RefCounted
## Moves the driver's hands and arms with the wheel, handbrake and gear lever.
##
## A hand holds one spot on the rim. When the wheel carries it too far round it
## lets go, swings back and takes a fresh hold, one hand at a time.

const RIM := 0.165
const HOME := {-1: deg_to_rad(168.0), 1: deg_to_rad(12.0)}  ## Left and right hand, from 3 o'clock.
const REACH := deg_to_rad(112.0)  ## Furthest a hand rides round with the rim.
const REGRIP_TIME := 0.20
const TRAVEL_TIME := 0.16  ## From the wheel to a lever.
const LEVER_TIME := 0.42
const SHOULDER := Vector3(0.185, 0.885, 0.385)  ## Beside the driver's middle, in a cabin that is not raised.
const UPPER := 0.31
const FORE := 0.275
const WRIST := Vector3(0.024, -0.004, 0.128)  ## In the right hand's own space.

enum Place { WHEEL, HANDBRAKE, LEVER }


class Arm:
	var side := 1  ## -1 left, 1 right.
	var hand: Node3D
	var bones: Skeleton3D
	var shoulder := Vector3.ZERO
	var elbow := Vector3.ZERO
	var wrist := Vector3.ZERO
	var grip := 0.0  ## Held spot on the rim, turning with the wheel.
	var from_angle := 0.0
	var regrip := 1.0  ## 0-1 through taking a fresh hold; 1 = holding.


var on_lever := false
var lever_push := 0.0
var brake_pull := 0.0
var arms: Array[Arm] = []

var _car: Car
var _wheel: Node3D
var _wheel_rest: Transform3D
var _handbrake: Node3D
var _lever: Node3D
var _middle := 0.0  ## X of the driver.
var _lever_timer := 0.0
var _away := 0.0  ## 0 = right hand on the wheel, 1 = on a lever.
var _place := Place.WHEEL
var _last_gear := 0


func _init(car: Car, parts: Dictionary) -> void:
	_car = car
	_wheel = parts.SteeringWheel
	_wheel_rest = _wheel.transform
	_handbrake = parts.Handbrake
	_lever = parts.Shifter
	_middle = _wheel.position.x
	for side: int in [-1, 1]:
		var arm := Arm.new()
		arm.side = side
		arm.hand = parts.HandLeft if side < 0 else parts.HandRight
		arm.bones = _give_bones(parts.ArmLeft if side < 0 else parts.ArmRight)
		arm.grip = HOME[side]
		arms.append(arm)
	pose(0.0)


## Turns the straight sleeve into a skin over two bones, folding softly at the elbow.
static func _give_bones(sleeve: MeshInstance3D) -> Skeleton3D:
	var skeleton := Skeleton3D.new()
	for bone: String in ["upper", "fore"]:
		skeleton.add_bone(bone)
	var skin := Skin.new()
	skin.add_bind(0, Transform3D.IDENTITY)
	skin.add_bind(1, Transform3D(Basis.IDENTITY, Vector3(0, 0, UPPER)))
	var bent := ArrayMesh.new()
	for surface in sleeve.mesh.get_surface_count():
		var arrays := sleeve.mesh.surface_get_arrays(surface)
		var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var cloth := PackedVector2Array()
		for place in places:
			var fore := smoothstep(UPPER - 0.055, UPPER + 0.055, -place.z)
			bones.append_array([0, 1, 0, 0])
			weights.append_array([1.0 - fore, fore, 0.0, 0.0])
			cloth.append(Vector2(absf(atan2(place.x, place.y)) * 0.048, -place.z))
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_TEX_UV] = cloth
		arrays[Mesh.ARRAY_TANGENT] = null
		bent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	sleeve.mesh = bent
	sleeve.skin = skin
	sleeve.transform = Transform3D.IDENTITY
	sleeve.add_sibling(skeleton)
	sleeve.reparent(skeleton, false)
	sleeve.skeleton = NodePath("..")
	return skeleton


func pose(dt: float) -> void:
	var turn := -_car.steer * CarModel.WHEEL_TURN
	_choose_place(dt)
	for arm in arms:
		_hold_rim(arm, turn, dt)
		var target := _on_rim(arm, _rim_angle(arm, turn), sin(arm.regrip * PI) * 0.035)
		if arm.side > 0 and _away > 0.0:
			var there := _on_handbrake() if _place == Place.HANDBRAKE else _on_lever()
			var t := smoothstep(0.0, 1.0, _away)
			target = target.interpolate_with(there, t)
			target.origin += Vector3(0.0, 0.03, 0.05) * sin(t * PI)
		_reach(arm, target)


func _choose_place(dt: float) -> void:
	var gear := _car.drivetrain.gear_wanted()
	# Forward gears change on the paddles. Reverse and pulling away from rest use the lever.
	if gear != _last_gear and (gear <= 0 or _last_gear <= 0) and _car.linear_velocity.length() < 6.0:
		_lever_timer = LEVER_TIME
	_last_gear = gear
	_lever_timer = maxf(_lever_timer - dt, 0.0)
	on_lever = _lever_timer > 0.0
	var wanted := Place.WHEEL
	if _car.handbrake > 0.05:
		wanted = Place.HANDBRAKE
	elif on_lever:
		wanted = Place.LEVER
	if wanted != Place.WHEEL and _place != wanted and _away <= 0.0:
		_place = wanted
	var going := wanted != Place.WHEEL and _place == wanted
	_away = move_toward(_away, 1.0 if going else 0.0, dt / TRAVEL_TIME)
	if _away <= 0.0:
		_place = Place.WHEEL
	# Levers only move once the hand has arrived.
	var held := smoothstep(0.8, 1.0, _away)
	brake_pull = _car.handbrake * held if _place == Place.HANDBRAKE else 0.0
	lever_push = held if _place == Place.LEVER else 0.0


func _rim_angle(arm: Arm, turn: float) -> float:
	return lerpf(arm.from_angle, arm.grip + turn, smoothstep(0.0, 1.0, arm.regrip)) if arm.regrip < 1.0 else arm.grip + turn


func _hold_rim(arm: Arm, turn: float, dt: float) -> void:
	var home: float = HOME[arm.side]
	if arm.side > 0 and _away >= 1.0:
		arm.grip = home - turn  # Comes back to wherever is comfortable.
		arm.regrip = 1.0
		return
	if arm.regrip < 1.0:
		arm.regrip = minf(arm.regrip + dt / REGRIP_TIME, 1.0)
	var off := arm.grip + turn - home
	if arm.regrip < 1.0 or absf(off) <= REACH:
		return
	var other := arms[0] if arm.side > 0 else arms[1]
	var other_busy := other.regrip < 1.0 or (other.side > 0 and _away > 0.0)
	if other_busy:
		# Let the rim slide through the fingers until the other hand is back.
		arm.grip -= off - signf(off) * REACH
		return
	arm.from_angle = home + off
	# Take hold a little ahead, ready to go on turning the same way.
	arm.grip = home - turn - signf(off) * deg_to_rad(35.0)
	arm.regrip = 0.0


func _shoulder(arm: Arm) -> Vector3:
	var cabin := _car.spec.cabin
	return Vector3(_middle + SHOULDER.x * arm.side, SHOULDER.y + cabin.y, SHOULDER.z + cabin.z)


## Hand closed round the rim, rolled so that the wrist leads back to the shoulder.
func _on_rim(arm: Arm, angle: float, lift: float) -> Transform3D:
	var right := _wheel_rest.basis.x
	var up := -_wheel_rest.basis.z
	var normal := _wheel_rest.basis.y
	var radial := right * cos(angle) + up * sin(angle)
	var along := up * cos(angle) - right * sin(angle)
	# The rim is flattened at the bottom.
	var flat_bottom := maxf(sin(angle) * RIM, -RIM * 0.90)
	var spot := _wheel_rest.origin + right * cos(angle) * RIM + up * flat_bottom
	return _grasp(arm, spot + normal * lift + radial * lift * 0.5, along * arm.side, normal, 0.45)


func _on_handbrake() -> Transform3D:
	var bar := _handbrake.transform
	return _grasp(arms[1], bar * Vector3(0.0, 0.292, 0.006), bar.basis.y, Vector3(0.0, 0.25, 1.0).normalized(), 0.7)


func _on_lever() -> Transform3D:
	var bar := _lever.transform
	return _grasp(arms[1], bar * Vector3(-0.032, 0.360, -0.010), bar.basis.y, Vector3(0.0, 0.45, 1.0).normalized(), 0.7)


## thumb = direction of the bar on the thumb's side, back = where the wrist points,
## follow = how much the wrist turns towards the shoulder instead.
func _grasp(arm: Arm, spot: Vector3, thumb: Vector3, back: Vector3, follow: float) -> Transform3D:
	var wanted := back.lerp((_shoulder(arm) - spot).normalized(), follow)
	wanted = (wanted - thumb * wanted.dot(thumb)).normalized()
	return Transform3D(Basis(thumb.cross(wanted), thumb, wanted), spot)


## Two-bone arm from the shoulder to the wrist, elbow down and out.
func _reach(arm: Arm, target: Transform3D) -> void:
	arm.hand.transform = target
	var wrist := target * Vector3(WRIST.x * arm.side, WRIST.y, WRIST.z)
	var shoulder := _shoulder(arm)
	var line := wrist - shoulder
	var longest := (UPPER + FORE) * 0.985
	if line.length() > longest:
		# The shoulder rolls forward to reach.
		shoulder = wrist - line.normalized() * longest
		line = wrist - shoulder
	var length := line.length()
	var ahead := line / length
	var along := (UPPER * UPPER - FORE * FORE + length * length) / (2.0 * length)
	var out := sqrt(maxf(UPPER * UPPER - along * along, 0.0))
	var pole := Vector3(0.55 * arm.side, -1.0, 0.1)
	pole = (pole - ahead * pole.dot(ahead)).normalized()
	var elbow := shoulder + ahead * along + pole * out
	arm.shoulder = shoulder
	arm.elbow = elbow
	arm.wrist = wrist
	var upper := _limb(shoulder, elbow, pole)
	arm.bones.set_bone_global_pose(0, upper)
	arm.bones.set_bone_global_pose(1, _limb(elbow, wrist, pole))


func _limb(from: Vector3, to: Vector3, outward: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(to - from, -outward), from)
