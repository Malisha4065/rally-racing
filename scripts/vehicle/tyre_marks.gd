class_name TyreMarks
extends MultiMeshInstance3D
## Tracks that the wheels leave on the ground. They darken or lighten what is
## under them, so they fit every kind of ground, in sun and in shade.

const MOST := 3200  ## Pieces, which last for about 350 m of driving.
const PIECE := 0.42  ## Metres.
const FOOTPRINT := 0.30  ## Metres of tyre that touch the ground, front to back.

## tint: times the colour of the ground. roll: how clear a rolling tyre's track
## is, 0 to 1. skid: the same for each m/s it slides. deep: how much of a groove.
const LOOKS := {
	Surface.Type.GRAVEL: {"tint": Color(0.60, 0.57, 0.55), "roll": 0.34, "skid": 0.10, "deep": 0.35},
	Surface.Type.TARMAC: {"tint": Color(0.36, 0.36, 0.38), "roll": 0.0, "skid": 0.16, "deep": 0.0},
	Surface.Type.GRASS: {"tint": Color(0.55, 0.50, 0.42), "roll": 0.40, "skid": 0.12, "deep": 0.4},
	Surface.Type.SAND: {"tint": Color(0.72, 0.68, 0.64), "roll": 0.75, "skid": 0.10, "deep": 0.9},
	Surface.Type.MUD: {"tint": Color(0.50, 0.47, 0.45), "roll": 0.7, "skid": 0.10, "deep": 0.8},
	Surface.Type.SNOW: {"tint": Color(0.66, 0.74, 0.85), "roll": 0.85, "skid": 0.08, "deep": 0.9},
	Surface.Type.ICE: {"tint": Color(1.55, 1.45, 1.38), "roll": 0.12, "skid": 0.16, "deep": 0.0},
	Surface.Type.PACKED_SAND: {"tint": Color(0.68, 0.64, 0.61), "roll": 0.55, "skid": 0.10, "deep": 0.6},
	Surface.Type.PACKED_SNOW: {"tint": Color(0.70, 0.78, 0.88), "roll": 0.55, "skid": 0.10, "deep": 0.55},
	Surface.Type.WET_TARMAC: {"tint": Color(0.55, 0.56, 0.58), "roll": 0.0, "skid": 0.10, "deep": 0.0},
}

## The end of the track that a wheel is making.
class End:
	var is_down := false
	var at := Vector3.ZERO
	var side := Vector3.ZERO  ## Half the width.
	var strength := 0.0
	var along := 0.0

var pieces_made := 0  ## For tests.

var _car: Car
var _ends: Array[End] = []
var _next := 0


func _init(car: Car, noise: Texture2D, sun: DirectionalLight3D) -> void:
	_car = car
	for i in 4:
		_ends.append(End.new())
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/tyre_mark.gdshader")
	look.set_shader_parameter("noise_tex", noise)
	look.set_shader_parameter("sun_way", sun.basis.z)
	look.render_priority = -10  # Under the dust.
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = look
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = MOST
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	clear()
	car.placed.connect(lift)


## Wipes all tracks away.
func clear() -> void:
	var none := PackedFloat32Array()
	none.resize(MOST * 20)
	multimesh.buffer = none
	_next = 0
	lift()


## The next tracks do not join on to the last ones.
func lift() -> void:
	for end in _ends:
		end.is_down = false


func _physics_process(_dt: float) -> void:
	if _car.freeze or not _car.is_inside_tree():
		return
	for i in 4:
		_draw(_ends[i], _car.wheels[i])


func _draw(end: End, wheel: Car.Wheel) -> void:
	if not wheel.grounded:
		end.is_down = false
		return
	var way := wheel.contact - end.at
	var length := way.length()
	if end.is_down and length < PIECE:
		return
	if length > PIECE * 6.0:  # Put somewhere else, or just landed.
		end.is_down = false
	var look: Dictionary = LOOKS[wheel.surface]
	var strength := clampf(look.roll + maxf(wheel.skid.length() - 1.0, 0.0) * look.skid, 0.0, 1.0)
	strength *= clampf(wheel.load / (_car.spec.mass * 2.45), 0.3, 1.0)
	if not end.is_down:
		# Starts from nothing at the next piece.
		end.is_down = true
		end.at = wheel.contact
		end.side = Vector3.ZERO
		end.strength = 0.0
		return
	way /= length
	# A wheel that goes sideways leaves a mark as wide as its footprint is long.
	var nose := -_car.global_basis.z
	if wheel.is_front:
		nose = nose.rotated(_car.global_basis.y, _car.steer_angle)
	var straight := absf(nose.dot(way))
	var width := _car.spec.wheel_width * straight + FOOTPRINT * sqrt(1.0 - minf(straight * straight, 1.0))
	var side := way.cross(wheel.normal).normalized() * width * 0.5
	if end.side == Vector3.ZERO:
		end.side = side
	if strength > 0.01 or end.strength > 0.01:
		_add(end, wheel, side, strength, length, look, 1.0 - smoothstep(1.0, 5.0, wheel.skid.length()))
	end.at = wheel.contact
	end.side = side
	end.strength = strength
	end.along = fmod(end.along + length, 64.0)


## The shader finds the shape of the piece where a transform would normally be.
func _add(end: End, wheel: Car.Wheel, side: Vector3, strength: float, length: float, look: Dictionary, tread: float) -> void:
	multimesh.set_instance_transform(_next, Transform3D(Basis(wheel.contact - end.at, end.side, side), end.at))
	var tint: Color = look.tint
	tint.a = look.deep
	multimesh.set_instance_color(_next, tint)
	# Whole numbers tell how clear the tread is, the rest how strong the mark.
	multimesh.set_instance_custom_data(_next, Color(end.along, end.along + length, minf(end.strength, 0.99) + roundf(tread * 9.0), minf(strength, 0.99)))
	_next = (_next + 1) % MOST
	pieces_made += 1
