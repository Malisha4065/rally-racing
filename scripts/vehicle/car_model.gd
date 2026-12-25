class_name CarModel
extends Node3D
## Shows a Blender-made car and moves its wheels, controls and lights.

const WHEEL_TURN := deg_to_rad(230.0)  ## Steering wheel angle at full lock.
const WIPE_ANGLE := deg_to_rad(96.0)
const WIPE_TIME := 1.15

## Plain materials: colour, roughness, metallic, weave.
const LOOKS := {
	"interior": [Color(0.56, 0.57, 0.58), 0.55, 0.0, 0],
	"trim": [Color(0.025, 0.026, 0.028), 0.45, 0.0, 0],
	"dark": [Color(0.022, 0.022, 0.024), 0.6, 0.0, 0],
	"flock": [Color(0.075, 0.075, 0.080), 0.95, 0.0, 2],
	"seat": [Color(0.075, 0.077, 0.088), 0.95, 0.0, 2],
	"carbon": [Color(0.075, 0.078, 0.082), 0.34, 0.0, 1],
	"rubber": [Color(0.030, 0.029, 0.028), 0.92, 0.0, 0],
	"metal": [Color(0.62, 0.63, 0.65), 0.34, 0.9, 0],
	"chrome": [Color(0.42, 0.46, 0.45), 0.05, 1.0, 0],
	"cage": [Color(0.70, 0.71, 0.70), 0.38, 0.0, 0],
	"rim": [Color(0.78, 0.78, 0.75), 0.35, 0.15, 0],
	"red": [Color(0.62, 0.025, 0.02), 0.45, 0.0, 0],
	"green": [Color(0.03, 0.42, 0.10), 0.45, 0.0, 0],
	"blue": [Color(0.03, 0.13, 0.55), 0.45, 0.0, 0],
	"belt": [Color(0.60, 0.10, 0.02), 0.85, 0.0, 2],
	"paint_white": [Color(0.8, 0.8, 0.8), 0.4, 0.0, 0],
	"lamp": [Color(0.02, 0.022, 0.025), 0.08, 0.0, 0],
	"screen_dim": [Color(0.01, 0.02, 0.025), 0.15, 0.0, 0],
	"headlight": [Color(0.75, 0.78, 0.82), 0.1, 0.4, 0],
	"daylight": [Color(0.9, 0.92, 0.95), 0.2, 0.0, 0],
	"taillight": [Color(0.35, 0.01, 0.01), 0.2, 0.0, 0],
	"brakelight": [Color(0.30, 0.01, 0.01), 0.2, 0.0, 0],
}
const GLOWS := {
	"headlight": [Color(1.0, 0.96, 0.88), 1.6],
	"daylight": [Color(0.9, 0.95, 1.0), 4.0],
	"taillight": [Color(1.0, 0.03, 0.02), 1.4],
	"brakelight": [Color(1.0, 0.04, 0.02), 0.0],
	"screen_dim": [Color(0.05, 0.35, 0.40), 0.12],
}

var car: Car
var dash := DashDisplay.new()
var wiping := false
var dirt := 0.0  ## 0 = just washed, 1 = end of a long stage.

var _parts := {}  ## Name -> node
var _rest := {}  ## Name -> starting basis
var _materials := {}
var _screen := SubViewport.new()
var _wipe_phase := 0.0
var _shift_push := 0.0


func _init(target: Car) -> void:
	car = target
	_make_materials()
	var scene: Node = load("res://assets/models/%s.glb" % car.spec.model).instantiate()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var at := part.transform
		part.get_parent().remove_child(part)
		part.owner = null
		var mesh: Mesh = part.mesh
		for i in mesh.get_surface_count():
			part.set_surface_override_material(i, _materials[mesh.surface_get_material(i).resource_name])
		if part.name in ["Wheel", "Brake"]:
			_parts[String(part.name)] = part
			continue
		part.transform = at
		add_child(part)
		_parts[String(part.name)] = part
		_rest[String(part.name)] = at.basis
	scene.free()
	# The body alone shades the cabin; thin tubes would only add speckles.
	for part: String in _parts:
		if part not in ["Body", "Details", "Wheel"]:
			_parts[part].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part: String in ["Body", "Details", "Glass", "Cockpit"]:
		_parts[part].set_instance_shader_parameter("can_dent", 1.0)
	car.damage.changed.connect(_show_damage)
	for i in 4:
		_add_wheel(car.wheels[i], i % 2 == 0)
	_parts.Wheel.free()
	_parts.Brake.free()

	dash.car = car
	_screen.size = DashDisplay.SIZE
	_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_screen.disable_3d = true
	_screen.add_child(dash)
	add_child(_screen)


func _ready() -> void:
	_materials.screen.set_shader_parameter("picture", _screen.get_texture())


func _make_materials() -> void:
	var part_shader: Shader = load("res://shaders/car_part.gdshader")
	for look: String in LOOKS:
		var material := ShaderMaterial.new()
		material.shader = part_shader
		material.set_shader_parameter("color", LOOKS[look][0])
		material.set_shader_parameter("roughness", LOOKS[look][1])
		material.set_shader_parameter("metallic", LOOKS[look][2])
		material.set_shader_parameter("weave", LOOKS[look][3])
		if GLOWS.has(look):
			material.set_shader_parameter("glow", GLOWS[look][0])
			material.set_shader_parameter("glow_strength", GLOWS[look][1])
		_materials[look] = material
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/car_paint.gdshader")
	paint.set_shader_parameter("livery", load("res://assets/textures/%s_livery.webp" % car.spec.model))
	paint.set_shader_parameter("mud_tex", load("res://assets/textures/gravel_loose_albedo.webp"))
	_materials.paint = paint
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/car_glass.gdshader")
	_materials.glass = glass
	var screen := ShaderMaterial.new()
	screen.shader = load("res://shaders/car_screen.gdshader")
	_materials.screen = screen


func _add_wheel(wheel: Car.Wheel, is_left: bool) -> void:
	wheel.hub = Node3D.new()
	wheel.visual = Node3D.new()
	wheel.hub.add_child(wheel.visual)
	add_child(wheel.hub)
	for name_: String in ["Wheel", "Brake"]:
		var copy: MeshInstance3D = _parts[name_].duplicate()
		# The model faces right; turn it round for the left side.
		copy.transform = Transform3D(Basis(Vector3.UP, PI if is_left else 0.0), Vector3.ZERO)
		(wheel.visual if name_ == "Wheel" else wheel.hub).add_child(copy)


## The dashboard is only drawn while someone is looking at it.
func set_inside(inside: bool) -> void:
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if inside else SubViewport.UPDATE_DISABLED
	dash.set_process(inside)


func _show_damage() -> void:
	var spots := []
	var pushes := []
	for i in Damage.MAX_DENTS:
		if i < car.damage.dents.size():
			var dent: Dictionary = car.damage.dents[i]
			spots.append(Vector4(dent.spot.x, dent.spot.y, dent.spot.z, dent.radius))
			pushes.append(Vector4(dent.push.x, dent.push.y, dent.push.z, dent.strength))
		else:
			spots.append(Vector4(0, 0, 0, 1))
			pushes.append(Vector4.ZERO)
	for look: String in _materials:
		if look != "screen":
			_materials[look].set_shader_parameter("dent_count", car.damage.dents.size())
			_materials[look].set_shader_parameter("dent_spot", spots)
			_materials[look].set_shader_parameter("dent_push", pushes)
	var lit := 1.0 if car.damage.front < 0.55 else 0.0
	for lamp: String in ["headlight", "daylight"]:
		_materials[lamp].set_shader_parameter("glow_strength", GLOWS[lamp][1] * lit)


func toggle_wipers() -> void:
	wiping = not wiping


func wash() -> void:
	dirt = 0.0
	_materials.paint.set_shader_parameter("dirt", 0.0)


func wiper_moving() -> bool:
	return _wipe_phase > 0.0 and _wipe_phase < 0.5


func _process(dt: float) -> void:
	_turn("SteeringWheel", Vector3.UP, -car.steer * WHEEL_TURN)
	_materials.brakelight.set_shader_parameter("glow_strength", 7.0 if car.brake_pedal() > 0.05 else 0.0)

	# One full sweep there and back; finish it before parking.
	if wiping or _wipe_phase > 0.0:
		_wipe_phase += dt / WIPE_TIME
		if _wipe_phase >= 1.0:
			_wipe_phase = fmod(_wipe_phase, 1.0) if wiping else 0.0
		var sweep := (0.5 - 0.5 * cos(_wipe_phase * TAU)) * WIPE_ANGLE
		_turn("WiperLeft", Vector3.UP, -sweep)
		_turn("WiperRight", Vector3.UP, -sweep)

	_shift_push = move_toward(_shift_push, 1.0 if car.drivetrain.is_shifting() else 0.0, dt * 14.0)
	_turn("Shifter", Vector3.RIGHT, _shift_push * 0.16)
	_turn("Handbrake", Vector3.RIGHT, car.handbrake * 0.30)

	if car.wheels[2].grounded and car.wheels[2].surface != Surface.Type.TARMAC:
		dirt = minf(dirt + car.linear_velocity.length() * dt / 9000.0, 1.0)
		_materials.paint.set_shader_parameter("dirt", dirt)


func _turn(part: String, axis: Vector3, angle: float) -> void:
	_parts[part].basis = _rest[part] * Basis(axis, angle)
