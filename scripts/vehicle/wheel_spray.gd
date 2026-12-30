class_name WheelSpray
extends Node3D
## What the wheels throw up: clouds of dust, powder snow and water, and bits
## such as stones and lumps of snow. Each piece is sent to the graphics chip
## once, when it starts. The shaders work out its flight from its age.

const MOST_CLOUDS := 560
const MOST_BITS := 900
const BITS_AT_ONCE := 40  ## Per frame.
const FULL_SPEED := 24.0  ## m/s at which rolling wheels throw up the most.

## cloud: colour, and how dense in alpha. roll: clouds for each metre a wheel
## rolls. skid: clouds for each metre the rubber slides over the ground.
## life: seconds. size: metres across at the start and the end.
## bits, bits_roll, bits_skid, bit_size: the same for bits.
const LOOKS := {
	Surface.Type.GRAVEL: {
		"cloud": Color(0.50, 0.45, 0.38, 0.42), "roll": 1.1, "skid": 0.8, "life": 2.3, "size": Vector2(0.5, 3.0),
		"bits": Color(0.30, 0.27, 0.23), "bits_roll": 0.35, "bits_skid": 1.9, "bit_size": 0.030},
	Surface.Type.TARMAC: {
		"cloud": Color(0.74, 0.74, 0.75, 0.20), "roll": 0.0, "skid": 0.35, "life": 1.6, "size": Vector2(0.4, 2.2),
		"bits": Color(0.1, 0.1, 0.1), "bits_roll": 0.0, "bits_skid": 0.0, "bit_size": 0.01},
	Surface.Type.GRASS: {
		"cloud": Color(0.36, 0.31, 0.24, 0.16), "roll": 0.12, "skid": 0.25, "life": 1.4, "size": Vector2(0.4, 1.8),
		"bits": Color(0.13, 0.12, 0.06), "bits_roll": 0.5, "bits_skid": 2.4, "bit_size": 0.045},
	Surface.Type.SAND: {
		"cloud": Color(0.80, 0.62, 0.44, 0.75), "roll": 1.7, "skid": 1.1, "life": 3.0, "size": Vector2(0.6, 4.2),
		"bits": Color(0.70, 0.52, 0.35), "bits_roll": 1.2, "bits_skid": 2.6, "bit_size": 0.022},
	Surface.Type.MUD: {
		"cloud": Color(0.30, 0.25, 0.20, 0.12), "roll": 0.1, "skid": 0.2, "life": 0.9, "size": Vector2(0.3, 1.2),
		"bits": Color(0.16, 0.12, 0.09), "bits_roll": 1.4, "bits_skid": 2.8, "bit_size": 0.045},
	Surface.Type.SNOW: {
		"cloud": Color(0.90, 0.93, 0.98, 0.75), "roll": 1.6, "skid": 1.1, "life": 2.1, "size": Vector2(0.6, 3.4),
		"bits": Color(0.92, 0.95, 1.0), "bits_roll": 1.6, "bits_skid": 2.8, "bit_size": 0.045},
	Surface.Type.ICE: {
		"cloud": Color(0.88, 0.93, 1.0, 0.22), "roll": 0.3, "skid": 0.30, "life": 1.3, "size": Vector2(0.35, 1.9),
		"bits": Color(0.85, 0.93, 1.0), "bits_roll": 0.2, "bits_skid": 1.6, "bit_size": 0.016},
	Surface.Type.PACKED_SAND: {
		"cloud": Color(0.78, 0.60, 0.43, 0.68), "roll": 1.6, "skid": 1.0, "life": 2.9, "size": Vector2(0.55, 3.9),
		"bits": Color(0.62, 0.46, 0.32), "bits_roll": 0.5, "bits_skid": 1.9, "bit_size": 0.022},
	Surface.Type.PACKED_SNOW: {
		"cloud": Color(0.90, 0.93, 0.98, 0.58), "roll": 1.3, "skid": 0.9, "life": 1.9, "size": Vector2(0.5, 3.0),
		"bits": Color(0.92, 0.95, 1.0), "bits_roll": 0.5, "bits_skid": 2.2, "bit_size": 0.030},
	Surface.Type.WET_TARMAC: {
		"cloud": Color(0.72, 0.77, 0.83, 0.34), "roll": 1.5, "skid": 0.3, "life": 0.9, "size": Vector2(0.45, 2.1),
		"bits": Color(0.75, 0.80, 0.86), "bits_roll": 2.2, "bits_skid": 1.4, "bit_size": 0.013},
}
## Gravel in the desert is sandy.
## Light from the sky, and how much of the sun reaches the road.
const SKY_LIGHT := {
	StageDef.Biome.FOREST: Color(0.34, 0.39, 0.44),
	StageDef.Biome.DESERT: Color(0.44, 0.47, 0.52),
	StageDef.Biome.WINTER: Color(0.54, 0.575, 0.63),
}
const OPEN := {StageDef.Biome.FOREST: 0.45}
const PALE := {StageDef.Biome.WINTER: 0.85}  ## Snow scatters the warm light until it is white.
const DESERT_DUST := Color(0.74, 0.58, 0.43, 0.60)

var wind := Vector3.ZERO  ## m/s, carries the clouds away.
var roof := 0.0  ## 1 where something overhead keeps the sun out.
var clouds_started := 0  ## For tests.
var bits_started := 0

var _car: Car
var _looks := {}
var _share := 1.0
var _open := 1.0
var _now := 0.0
var _clouds := MultiMeshInstance3D.new()
var _bits := MultiMeshInstance3D.new()
var _cloud_look := ShaderMaterial.new()
var _bit_look := ShaderMaterial.new()
var _next_cloud := 0
var _next_bit := 0
## Parts of a cloud or bit that each wheel still owes, and those of the body.
var _owed_clouds := PackedFloat32Array([0, 0, 0, 0, 0])
var _owed_bits := PackedFloat32Array([0, 0, 0, 0, 0])
var _rng := RandomNumberGenerator.new()


func _init(car: Car, biome: StageDef.Biome, ground: GroundMaterial, sun: DirectionalLight3D) -> void:
	_car = car
	_open = OPEN.get(biome, 1.0)
	_rng.seed = 11
	_looks = LOOKS.duplicate(true)
	if biome == StageDef.Biome.DESERT:
		_looks[Surface.Type.GRAVEL].roll = 1.4
		_looks[Surface.Type.GRAVEL].size = Vector2(0.5, 3.6)
		_looks[Surface.Type.GRAVEL].cloud = DESERT_DUST
	_cloud_look.shader = load("res://shaders/dust_cloud.gdshader")
	_cloud_look.set_shader_parameter("noise_tex", ground.get_shader_parameter("noise_tex"))
	_cloud_look.render_priority = -2  # Behind the windows of the car.
	_bit_look.shader = load("res://shaders/thrown_bits.gdshader")
	_bit_look.render_priority = -1
	for look: ShaderMaterial in [_cloud_look, _bit_look]:
		look.set_shader_parameter("car_size", car.spec.body_size)
		look.set_shader_parameter("sun_way", sun.basis.z)
		look.set_shader_parameter("sun_light", sun.light_color.srgb_to_linear().lerp(Color.WHITE * 0.8, PALE.get(biome, 0.0)) * sun.light_energy)
		look.set_shader_parameter("sky_light", SKY_LIGHT[biome].srgb_to_linear() * 1.7)
		for part in ["far_shade", "shade_area"]:
			look.set_shader_parameter(part, ground.get_shader_parameter(part))
	_clouds.multimesh = _many(MOST_CLOUDS, _cloud_look)
	_bits.multimesh = _many(MOST_BITS, _bit_look)
	for part in [_clouds, _bits]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		part.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
		add_child(part)
	clear()
	car.placed.connect(clear)


func _many(count: int, look: Material) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = look
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = count
	return many


## share: of the full amount, 0 for none at all.
func set_detail(share: float) -> void:
	_share = share
	visible = share > 0.0
	if not visible:
		clear()


## Takes everything out of the air.
func clear() -> void:
	_next_cloud = 0
	_next_bit = 0
	for part in [_clouds, _bits]:
		var none := PackedFloat32Array()
		none.resize(part.multimesh.instance_count * 20)
		part.multimesh.buffer = none


func _process(dt: float) -> void:
	if not visible or not _car.is_inside_tree():
		return
	_now += dt
	var pose := _car.get_global_transform_interpolated()
	var to_car := Projection(pose.affine_inverse())
	for look: ShaderMaterial in [_cloud_look, _bit_look]:
		look.set_shader_parameter("now", _now)
		look.set_shader_parameter("to_car", to_car)
		look.set_shader_parameter("open", _open * (1.0 - 0.85 * roof))
	if _car.freeze:
		return
	var left := BITS_AT_ONCE
	for i in 4:
		var wheel := _car.wheels[i]
		if wheel.grounded:
			left -= _throw(i, wheel, pose, dt, left)
	if _car.in_snow > 0.05:
		_plough(pose, dt)


## Returns how many bits it threw.
func _throw(i: int, wheel: Car.Wheel, pose: Transform3D, dt: float, most: int) -> int:
	var look: Dictionary = _looks[wheel.surface]
	var velocity := _car.linear_velocity
	var speed := velocity.length()
	var skid := wheel.skid.length()
	# A tyre throws little until the rubber really moves over the ground.
	skid = maxf(skid - 0.6, 0.0)
	# Even a slow wheel stirs up a little.
	var rolled := speed * maxf(smoothstep(3.0, FULL_SPEED, speed), 0.5 * smoothstep(0.8, 2.5, speed) * smoothstep(12.0, 3.0, speed))
	var small := lerpf(0.4, 1.0, smoothstep(2.0, 11.0, speed + skid * 1.5))
	var press := clampf(wheel.load / (_car.spec.mass * 2.45), 0.0, 1.4)
	var behind := pose.basis.z * _car.spec.wheel_radius * 0.7
	var at := pose * wheel.position
	at.y += wheel.contact.y - (_car.global_transform * wheel.position).y + 0.08

	_owed_clouds[i] += (rolled * look.roll + skid * look.skid) * press * _share * dt
	# Few clouds have to look like many.
	var tint: Color = look.cloud
	tint.a = minf(tint.a / sqrt(_share), 0.9) * maxf(smoothstep(1.0, 9.0, rolled + skid * 1.5), 0.45 * smoothstep(0.1, 0.8, rolled))
	while _owed_clouds[i] >= 1.0:
		_owed_clouds[i] -= 1.0
		var ago := _rng.randf() * dt
		var way := velocity * _rng.randf_range(0.12, 0.34) + wheel.skid * _rng.randf_range(0.15, 0.45) + _scatter(0.9)
		way.y = absf(way.y) * 0.5 + _rng.randf_range(0.3, 1.1) + minf(skid * 0.06, 0.8)
		_start_cloud(at + behind - velocity * ago + _scatter(0.12), way, look, tint, ago, small)

	_owed_bits[i] += (rolled * look.bits_roll + skid * look.bits_skid) * press * _share * dt
	var thrown := 0
	while _owed_bits[i] >= 1.0:
		_owed_bits[i] -= 1.0
		if thrown >= most:
			continue
		thrown += 1
		var ago := _rng.randf() * dt
		var way := velocity * _rng.randf_range(0.05, 0.35) + wheel.skid * _rng.randf_range(0.25, 0.95) + _scatter(1.1)
		way.y = _rng.randf_range(0.6, 2.2) + (skid * 0.22 + speed * 0.05) * _rng.randf()
		_start_bit(at + behind * 0.8 - velocity * ago + _scatter(0.08), way, look, ago)
	return thrown


## The nose and sides burst through a snowbank.
func _plough(pose: Transform3D, dt: float) -> void:
	var velocity := _car.linear_velocity
	var hard := _car.in_snow * clampf(velocity.length() / 12.0, 0.0, 2.0)
	var look: Dictionary = _looks[Surface.Type.SNOW]
	var side := _car.snow_side
	_owed_clouds[4] += hard * 34.0 * _share * dt
	while _owed_clouds[4] >= 1.0:
		_owed_clouds[4] -= 1.0
		var spot := pose * (side + Vector3(0.0, _rng.randf_range(0.0, 0.5), _rng.randf_range(-0.4, 0.8)))
		var way := velocity * _rng.randf_range(0.25, 0.6) + _scatter(1.6) + Vector3.UP * _rng.randf_range(1.0, 3.2)
		_start_cloud(spot, way, look, look.cloud, 0.0)
	_owed_bits[4] += hard * 90.0 * _share * dt
	while _owed_bits[4] >= 1.0:
		_owed_bits[4] -= 1.0
		var spot := pose * (side + Vector3(0.0, _rng.randf_range(0.0, 0.5), _rng.randf_range(-0.4, 0.4)))
		var way := velocity * _rng.randf_range(0.4, 0.95) + _scatter(2.0) + Vector3.UP * _rng.randf_range(1.5, 4.5)
		_start_bit(spot, way, look, 0.0)


func _scatter(reach: float) -> Vector3:
	return Vector3(_rng.randf_range(-reach, reach), _rng.randf_range(-reach, reach), _rng.randf_range(-reach, reach))


## The shader finds these numbers where a transform would normally be.
func _start_cloud(at: Vector3, way: Vector3, look: Dictionary, tint: Color, ago: float, scale_ := 1.0) -> void:
	var many := _clouds.multimesh
	var life: float = look.life * _rng.randf_range(0.65, 1.25)
	var sizes: Vector2 = look.size * _rng.randf_range(0.75, 1.2) * scale_
	many.set_instance_transform(_next_cloud, Transform3D(Basis(way, Vector3(sizes.x, sizes.y, life), Vector3(_now - ago, _rng.randf(), 0.0)), at))
	many.set_instance_color(_next_cloud, tint)
	many.set_instance_custom_data(_next_cloud, Color(wind.x, wind.y, wind.z))
	_next_cloud = (_next_cloud + 1) % MOST_CLOUDS
	clouds_started += 1


func _start_bit(at: Vector3, way: Vector3, look: Dictionary, ago: float) -> void:
	var many := _bits.multimesh
	var size: float = look.bit_size * _rng.randf_range(0.5, 1.6)
	many.set_instance_transform(_next_bit, Transform3D(Basis(way, Vector3(size, 0.0, _rng.randf_range(0.5, 1.1)), Vector3(_now - ago, _rng.randf(), 0.0)), at))
	many.set_instance_color(_next_bit, look.bits)
	_next_bit = (_next_bit + 1) % MOST_BITS
	bits_started += 1
