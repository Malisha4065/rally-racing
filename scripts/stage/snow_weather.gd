class_name SnowWeather
extends Node3D
## Falling snow, and snow that the wind drags over the open parts of the pass.
## How much of each depends on the place, and on the graphics settings.

const WIND_WAY := Vector3(0.8, 0.0, -0.6)
const CALM := 1.2  ## m/s in the shelter of the valley,
const GALE := 13.0  ## and on the open summit.
const MOST_FLAKES := 4200
const MOST_VEILS := 60
const REACH := 95.0  ## Metres away at which a veil starts anew.
const CLEAR_AIR := 0.00042  ## Haze, as in DaySky, and with the thickest snow.
const THICK_AIR := 0.0022

class Veil:
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var age := 1.0
	var life := 1.0
	var size := Vector2.ONE
	var luck := 0.0

var wind := 0.0  ## 0 to 1 at the car, for the sound and the ground.
var blow := Vector3.ZERO  ## m/s and which way.
var snowfall := 0.0
var in_gallery := 0.0

var _path: StagePath
var _car: Car
var _ground: GroundMaterial
var _environment: Environment
var _flakes := MultiMeshInstance3D.new()
var _snow := ShaderMaterial.new()
var _drift := MultiMeshInstance3D.new()
var _veils: Array[Veil] = []
var _travelled := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func _init(path: StagePath, car: Car, ground: GroundMaterial, environment: Environment) -> void:
	_path = path
	_car = car
	_ground = ground
	_environment = environment
	_rng.seed = 7
	_snow.shader = load("res://shaders/snowfall.gdshader")
	_snow.set_shader_parameter("car_size", car.spec.body_size)
	_snow.render_priority = -1  # Behind the windows of the car.
	_flakes.multimesh = _many(MOST_FLAKES, _snow)
	for i in MOST_FLAKES:
		_flakes.multimesh.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/spindrift.gdshader")
	look.set_shader_parameter("noise_tex", ground.get_shader_parameter("noise_tex"))
	look.render_priority = -2
	_drift.multimesh = _many(MOST_VEILS, look)
	for i in MOST_VEILS:
		_veils.append(Veil.new())
	for part in [_flakes, _drift]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		part.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
		add_child(part)


func _many(count: int, look: Material) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = count
	return many


## flakes and veils: how many of each to draw.
func set_detail(flakes: int, veils: int) -> void:
	_flakes.multimesh.visible_instance_count = mini(flakes, MOST_FLAKES)
	_drift.multimesh.visible_instance_count = mini(veils, MOST_VEILS)


func _process(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not _car.is_inside_tree():
		return
	var at := _car.global_position
	var place := _path.locate(at.x, at.z)
	if place.x < 32.0:
		var distance := place.y * StagePath.SPACING
		var follow := 1.0 - exp(-dt * 1.5)
		wind = lerpf(wind, _path.value_at(_path.wind, distance), follow)
		snowfall = lerpf(snowfall, _path.value_at(_path.snowfall, distance), follow)
		in_gallery = _path.plan.in_gallery(distance, 6.0)
	var gust := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.0007) * sin(Time.get_ticks_msec() * 0.00043)
	blow = WIND_WAY * lerpf(CALM, GALE, wind) * gust + Vector3.DOWN * 1.5
	_travelled += blow * dt
	_snow.set_shader_parameter("travelled", _travelled)
	_snow.set_shader_parameter("wind", blow)
	_snow.set_shader_parameter("moving", _car.linear_velocity)
	_snow.set_shader_parameter("amount", snowfall * (1.0 - in_gallery))
	_snow.set_shader_parameter("to_car", Projection(_car.get_global_transform_interpolated().affine_inverse()))
	_ground.set_shader_parameter("blowing", wind * (1.0 - 0.8 * in_gallery))
	_environment.fog_density = lerpf(CLEAR_AIR, THICK_AIR, snowfall * snowfall * (0.35 + 0.65 * wind))
	_drag_veils(dt, camera)


## Each veil runs before the wind, close to the ground, and then dies down.
func _drag_veils(dt: float, camera: Camera3D) -> void:
	var many := _drift.multimesh
	var shown := many.visible_instance_count
	var strength := smoothstep(0.25, 0.9, wind) * (1.0 - in_gallery)
	_drift.visible = strength > 0.0 and shown != 0
	if not _drift.visible:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var spawned := 0
	for i in (shown if shown >= 0 else MOST_VEILS):
		var veil := _veils[i]
		veil.age += dt
		if veil.age >= veil.life or veil.from.distance_squared_to(eye) > REACH * REACH:
			if spawned >= 3:
				continue
			spawned += 1
			_start_veil(veil, eye, ahead)
		var part := veil.age / veil.life
		var spot := veil.from.lerp(veil.to, part)
		var along := (veil.to - veil.from).normalized()
		# Upright along the wind, turned a little so it never shows edge on.
		var look := (eye - spot).slide(along)
		var up := look.normalized().cross(along)
		if up.y < 0.0:
			up = -up
		up = (up + Vector3.UP * 0.8).slide(along).normalized()
		var turn := Basis(along * veil.size.x, up * veil.size.y, along.cross(up))
		many.set_instance_transform(i, Transform3D(turn, spot + up * veil.size.y * 0.42))
		many.set_instance_custom_data(i, Color(sin(PI * part) * strength, veil.luck, 0.0))


func _start_veil(veil: Veil, eye: Vector3, ahead: Vector3) -> void:
	var spot := eye + ahead * _rng.randf_range(6.0, 62.0) + ahead.cross(Vector3.UP).normalized() * _rng.randf_range(-26.0, 26.0)
	veil.age = 0.0
	veil.life = _rng.randf_range(1.6, 3.0)
	veil.luck = _rng.randf()
	veil.size = Vector2(_rng.randf_range(9.0, 20.0), _rng.randf_range(0.8, 2.6))
	var run := Vector3(blow.x, 0.0, blow.z) * veil.life * 0.75
	veil.from = Vector3(spot.x, 0.0, spot.z) - run * 0.5
	veil.to = veil.from + run
	veil.from.y = _path.ground(veil.from.x, veil.from.z).x
	veil.to.y = _path.ground(veil.to.x, veil.to.z).x
