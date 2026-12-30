class_name CarModel
extends Node3D
## Shows a Blender-made car and moves its wheels, controls and lights.

## Driving here leaves no dust or mud on the car.
const CLEAN := [Surface.Type.TARMAC, Surface.Type.WET_TARMAC, Surface.Type.SNOW, Surface.Type.PACKED_SNOW, Surface.Type.ICE]
const WHEEL_TURN := deg_to_rad(230.0)  ## Steering wheel angle at full lock.
const WIPE_ANGLE := deg_to_rad(96.0)
const WIPE_TIME := 1.15
const WHEEL_PARTS := ["Wheel", "Brake"]  ## Copied to each corner.
const UNSPRUNG := ["AxleFront", "AxleRear", "Coil"]  ## Follow the wheels, not the body.
const FRESH_DIRT := 0.12  ## The drive to the start leaves a little dust.

## Materials: colour, roughness, metallic, kind (0 hard, 1 carbon, 2 suede,
## 3 leather or moulded plastic, 4 cloth), pattern tiles per metre, depth, wear.
const LOOKS := {
	"interior": [Color(0.42, 0.43, 0.45), 0.55, 0.0, 0, 9.0, 0.25, 0.6],
	"trim": [Color(0.150, 0.152, 0.158), 0.50, 0.0, 3, 22.0, 0.25, 0.3],
	"gloss": [Color(0.075, 0.076, 0.080), 0.16, 0.0, 0, 9.0, 0.0, 0.0],
	"mesh": [Color(0.22, 0.22, 0.23), 0.45, 0.6, 5, 9.0, 0.0, 0.0],
	"strap": [Color(0.80, 0.10, 0.06), 0.85, 0.0, 4, 13.0, 0.90, 0.0],
	"dark": [Color(0.090, 0.090, 0.094), 0.65, 0.0, 0, 9.0, 0.0, 0.0],
	"plastic": [Color(0.185, 0.187, 0.192), 0.58, 0.0, 3, 24.0, 0.45, 0.4],
	"flock": [Color(0.245, 0.245, 0.252), 0.97, 0.0, 2, 14.0, 0.40, 0.0],
	"suede": [Color(0.185, 0.185, 0.192), 0.95, 0.0, 2, 17.0, 0.50, 0.0],
	"seat": [Color(0.200, 0.205, 0.225), 0.95, 0.0, 4, 16.0, 0.80, 0.0],
	"seat_edge": [Color(0.150, 0.150, 0.155), 0.60, 0.0, 3, 12.0, 0.50, 0.0],
	"stitch": [Color(0.860, 0.420, 0.140), 0.85, 0.0, 0, 9.0, 0.0, 0.0],
	"padding": [Color(0.165, 0.165, 0.170), 0.90, 0.0, 3, 9.0, 0.60, 0.0],
	"foam": [Color(0.250, 0.252, 0.262), 0.95, 0.0, 3, 18.0, 0.70, 0.0],
	"carbon": [Color(0.200, 0.203, 0.210), 0.30, 0.0, 1, 12.0, 0.0, 0.5],
	"rubber": [Color(0.165, 0.162, 0.158), 0.90, 0.0, 0, 7.0, 0.35, 0.0],
	"metal": [Color(0.740, 0.745, 0.760), 0.38, 0.95, 0, 9.0, 0.10, 0.9],
	"anodised": [Color(0.340, 0.345, 0.360), 0.40, 0.75, 0, 9.0, 0.06, 0.8],
	"chrome": [Color(0.42, 0.46, 0.45), 0.05, 1.0, 0, 9.0, 0.0, 0.0],
	"cage": [Color(0.740, 0.750, 0.745), 0.42, 0.0, 0, 12.0, 0.12, 0.7],
	"weld": [Color(0.46, 0.47, 0.48), 0.50, 0.3, 0, 40.0, 0.80, 0.0],
	"rim": [Color(0.84, 0.84, 0.82), 0.34, 0.0, 0, 9.0, 0.08, 0.8],
	"bronze": [Color(0.46, 0.36, 0.25), 0.40, 0.70, 0, 9.0, 0.08, 0.7],
	"board": [Color(0.86, 0.30, 0.05), 0.55, 0.0, 3, 20.0, 0.30, 0.5],
	"red": [Color(0.55, 0.022, 0.018), 0.45, 0.0, 0, 9.0, 0.06, 0.6],
	"green": [Color(0.03, 0.36, 0.09), 0.45, 0.0, 0, 9.0, 0.0, 0.3],
	"blue": [Color(0.03, 0.12, 0.50), 0.45, 0.0, 0, 9.0, 0.0, 0.3],
	"yellow": [Color(0.75, 0.46, 0.02), 0.45, 0.0, 0, 9.0, 0.0, 0.3],
	"belt": [Color(0.700, 0.170, 0.080), 0.80, 0.0, 4, 13.0, 0.90, 0.0],
	"paint_white": [Color(0.75, 0.75, 0.74), 0.4, 0.0, 0, 9.0, 0.0, 0.3],
	"labels": [Color.WHITE, 0.55, 0.0, 0, 9.0, 0.0, 0.5],
	"suit": [Color(0.225, 0.250, 0.315), 0.92, 0.0, 4, 22.0, 0.60, 0.0],
	"glove": [Color(0.285, 0.285, 0.295), 0.90, 0.0, 4, 26.0, 0.70, 0.0],
	"glove_dark": [Color(0.170, 0.170, 0.178), 0.78, 0.0, 3, 16.0, 0.70, 0.0],
	"glove_accent": [Color(0.840, 0.380, 0.090), 0.80, 0.0, 3, 16.0, 0.50, 0.0],
	"helmet": [Color(0.860, 0.865, 0.860), 0.18, 0.0, 0, 9.0, 0.0, 0.3],
	"helmet_dark": [Color(0.100, 0.145, 0.270), 0.18, 0.0, 0, 9.0, 0.0, 0.3],
	"visor": [Color(0.060, 0.065, 0.070), 0.05, 0.3, 0, 9.0, 0.0, 0.0],
	"lamp": [Color(0.02, 0.022, 0.025), 0.08, 0.0, 0, 9.0, 0.0, 0.0],
	"headlight": [Color(0.75, 0.78, 0.82), 0.1, 0.4, 0, 9.0, 0.0, 0.0],
	"daylight": [Color(0.9, 0.92, 0.95), 0.2, 0.0, 0, 9.0, 0.0, 0.0],
	"taillight": [Color(0.35, 0.01, 0.01), 0.2, 0.0, 0, 9.0, 0.0, 0.0],
	"brakelight": [Color(0.30, 0.01, 0.01), 0.2, 0.0, 0, 9.0, 0.0, 0.0],
}
## Second and third colour of striped cloth.
const STRIPES := {
	"suit": [Color(0.62, 0.63, 0.62), Color(0.80, 0.34, 0.09)],
	"glove": [Color(0.17, 0.17, 0.178), Color(0.80, 0.34, 0.09)],
	"helmet": [Color(0.10, 0.145, 0.27), Color(0.84, 0.38, 0.09)],
	"helmet_dark": [Color(0.86, 0.865, 0.86), Color(0.84, 0.38, 0.09)],
}
const GLOWS := {
	"headlight": [Color(1.0, 0.96, 0.88), 0.9],
	"daylight": [Color(0.9, 0.95, 1.0), 2.6],
	"taillight": [Color(1.0, 0.03, 0.02), 1.4],
	"brakelight": [Color(1.0, 0.04, 0.02), 0.0],
}

var car: Car
var shell := Node3D.new()  ## Everything that sits on the springs.
var sway: BodySway
var dash := DashDisplay.new()
var crew: CrewPose
var mirror: ShaderMaterial
var wiping := false
var dirt := FRESH_DIRT  ## 0 = just washed, 1 = end of a long stage.

var _shown_dirt := 0.0
var _parts := {}  ## Name -> node
var _rest := {}  ## Name -> starting basis
var _materials := {}
var _screen := SubViewport.new()
var _wipe_phase := 0.0
var _shift_push := 0.0
var _coils: Array[Node3D] = []


func _init(target: Car) -> void:
	car = target
	sway = BodySway.new(car)
	add_child(shell)
	_make_materials()
	var scene: Node = load("res://assets/models/%s.glb" % car.spec.model).instantiate()
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var at := part.transform
		part.get_parent().remove_child(part)
		part.owner = null
		var mesh: Mesh = part.mesh
		for i in mesh.get_surface_count():
			part.set_surface_override_material(i, _materials[mesh.surface_get_material(i).resource_name])
		if String(part.name) in WHEEL_PARTS:
			_parts[String(part.name)] = part
			continue
		part.transform = at
		(self if String(part.name) in UNSPRUNG else shell).add_child(part)
		_parts[String(part.name)] = part
		_rest[String(part.name)] = at.basis
	scene.free()
	# A light stand-in casts the shadow of the whole car.
	for part: String in _parts:
		if part != "Wheel":
			_parts[part].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parts.Shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_parts.Details.set_instance_shader_parameter("outside", 1.0)
	for part: String in WHEEL_PARTS:
		_parts[part].set_instance_shader_parameter("outside", 2.0)
	for part: String in ["AxleFront", "AxleRear", "Coil"]:
		if _parts.has(part):
			_parts[part].set_instance_shader_parameter("outside", 2.0)
	for part: String in ["Body", "Details", "Glass", "Cockpit", "Shadow"]:
		_parts[part].set_instance_shader_parameter("can_dent", 1.0)
	for shade in car.spec.shades:
		_add_shade(shade[0], shade[1])
	car.damage.changed.connect(_show_damage)
	for i in 4:
		_add_wheel(car.wheels[i], i % 2 == 0)
	_find_axles()
	_parts.Wheel.free()
	_parts.Brake.free()

	for arm: String in ["ArmLeft", "ArmRight"]:
		var cloth: ShaderMaterial = _materials.suit_sleeve
		_parts[arm].set_surface_override_material(0, cloth)
	crew = CrewPose.new(car, _parts)
	dash.car = car
	_screen.size = DashDisplay.SIZE
	_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_screen.disable_3d = true
	_screen.add_child(dash)
	add_child(_screen)


## The detailed cabin casts no shadow, so plain boxes stand in for its big shapes.
func _add_shade(at: Vector3, size: Vector3) -> void:
	var shade := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	shade.mesh = box
	shade.position = at
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shell.add_child(shade)


func _ready() -> void:
	_show_dirt()
	for look: String in ["screen", "trip"]:
		_materials[look].set_shader_parameter("picture", _screen.get_texture())


func _make_materials() -> void:
	var part_shader: Shader = load("res://shaders/car_part.gdshader")
	var detail: Texture2D = load("res://assets/textures/car_detail.png")
	var mud: Texture2D = load("res://assets/textures/gravel_loose_albedo.webp")
	for look: String in LOOKS:
		var material := ShaderMaterial.new()
		material.shader = part_shader
		material.set_shader_parameter("color", LOOKS[look][0])
		material.set_shader_parameter("roughness", LOOKS[look][1])
		material.set_shader_parameter("metallic", LOOKS[look][2])
		material.set_shader_parameter("kind", LOOKS[look][3])
		material.set_shader_parameter("scale", LOOKS[look][4])
		material.set_shader_parameter("grain", LOOKS[look][5])
		material.set_shader_parameter("wear", LOOKS[look][6])
		material.set_shader_parameter("detail_tex", detail)
		material.set_shader_parameter("mud_tex", mud)
		material.set_shader_parameter("dirt_height", car.spec.dirt_height)
		if look == "labels":
			material.set_shader_parameter("pictured", true)
			material.set_shader_parameter("picture", load("res://assets/textures/%s.webp" % car.spec.labels))
		if STRIPES.has(look):
			material.set_shader_parameter("striped", true)
			material.set_shader_parameter("second_color", STRIPES[look][0])
			material.set_shader_parameter("third_color", STRIPES[look][1])
		if GLOWS.has(look):
			material.set_shader_parameter("glow", GLOWS[look][0])
			material.set_shader_parameter("glow_strength", GLOWS[look][1])
		_materials[look] = material
	_materials.suit_sleeve = _materials.suit.duplicate()
	_materials.suit_sleeve.set_shader_parameter("mapped", true)
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/car_paint.gdshader")
	paint.set_shader_parameter("livery", load("res://assets/textures/%s_livery.webp" % car.spec.model))
	paint.set_shader_parameter("mud_tex", mud)
	paint.set_shader_parameter("detail_tex", detail)
	paint.set_shader_parameter("dirt_height", car.spec.dirt_height)
	paint.set_shader_parameter("panels", load("res://assets/textures/%s_panels.webp" % car.spec.model))
	_materials.paint = paint
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/car_glass.gdshader")
	glass.set_shader_parameter("detail_tex", detail)
	_materials.glass = glass
	for look: String in ["lens", "lens_red"]:
		var cover := glass.duplicate()
		cover.set_shader_parameter("cover", true)
		cover.set_shader_parameter("tint", Color(0.75, 0.78, 0.80) if look == "lens" else Color(0.45, 0.01, 0.01))
		_materials[look] = cover
	mirror = ShaderMaterial.new()
	mirror.shader = load("res://shaders/car_mirror.gdshader")
	mirror.set_shader_parameter("detail_tex", detail)
	mirror.set_shader_parameter("facing", car.spec.mirror_facing)
	mirror.set_shader_parameter("screen", car.spec.rear_screen)
	mirror.set_shader_parameter("screen_half", car.spec.rear_screen_half)
	_materials.mirror = mirror
	var split := DashDisplay.DASH_HEIGHT / DashDisplay.SIZE.y
	for look: String in ["screen", "trip"]:
		var screen := ShaderMaterial.new()
		screen.shader = load("res://shaders/car_screen.gdshader")
		screen.set_shader_parameter("rows", Vector2(0.0, split) if look == "screen" else Vector2(split, 1.0 - split))
		_materials[look] = screen


func _add_wheel(wheel: Car.Wheel, is_left: bool) -> void:
	wheel.hub = Node3D.new()
	wheel.visual = Node3D.new()
	wheel.hub.add_child(wheel.visual)
	add_child(wheel.hub)
	for name_: String in WHEEL_PARTS:
		var copy: MeshInstance3D = _parts[name_].duplicate()
		# The model faces right; turn it round for the left side.
		copy.transform = Transform3D(Basis(Vector3.UP, PI if is_left else 0.0), Vector3.ZERO)
		(wheel.visual if name_ == "Wheel" else wheel.hub).add_child(copy)


## Cars with live axles show them, with a spring and damper at each corner.
func _find_axles() -> void:
	if not _parts.has("Coil"):
		return
	var first: MeshInstance3D = _parts.Coil
	for i in 4:
		var coil: MeshInstance3D = first if i == 1 else first.duplicate()
		coil.position = Vector3(first.position.x * (-1.0 if i % 2 == 0 else 1.0), first.position.y, first.position.z * (1.0 if i < 2 else -1.0))
		if i != 1:
			add_child(coil)
		_coils.append(coil)


## Wheels move in physics steps, and what hangs on them has to follow.
func _physics_process(dt: float) -> void:
	shell.transform = sway.step(dt)
	if _coils.is_empty():
		return
	for end in 2:
		var left := car.wheels[end * 2].hub.position
		var right := car.wheels[end * 2 + 1].hub.position
		var axle: Node3D = _parts.AxleFront if end == 0 else _parts.AxleRear
		axle.transform = Transform3D(Basis(Vector3.BACK, atan2(right.y - left.y, right.x - left.x)), (left + right) * 0.5)
		for i in 2:
			var coil := _coils[end * 2 + i]
			var foot := lerpf(left.y, right.y, 0.5 + coil.position.x / car.spec.track)
			coil.scale.y = clampf((coil.position.y - foot) / (coil.position.y - car.spec.wheel_radius), 0.3, 1.6)


## The dashboard is only drawn while someone is looking at it.
func set_inside(inside: bool) -> void:
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE if inside else SubViewport.UPDATE_DISABLED
	dash.set_process(inside)
	# The driver does not see their own helmet.
	_parts.DriverHead.visible = not inside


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
		if look not in ["screen", "trip", "mirror"]:
			_materials[look].set_shader_parameter("dent_count", car.damage.dents.size())
			_materials[look].set_shader_parameter("dent_spot", spots)
			_materials[look].set_shader_parameter("dent_push", pushes)
	var lit := 1.0 if car.damage.front < 0.55 else 0.0
	for lamp: String in ["headlight", "daylight"]:
		_materials[lamp].set_shader_parameter("glow_strength", GLOWS[lamp][1] * lit)


func toggle_wipers() -> void:
	wiping = not wiping


func wash() -> void:
	dirt = FRESH_DIRT
	_show_dirt()


func _show_dirt() -> void:
	for look: String in _materials:
		if look not in ["screen", "trip", "mirror", "glass", "lens", "lens_red"]:
			_materials[look].set_shader_parameter("dirt", dirt)


func wiper_moving() -> bool:
	return _wipe_phase > 0.0 and _wipe_phase < 0.5


func _process(dt: float) -> void:
	_turn("SteeringWheel", Vector3.UP, -car.steer * WHEEL_TURN)
	crew.pose(dt)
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
	var paddle := "PaddleRight" if car.drivetrain.gear_wanted() >= car.drivetrain.gear else "PaddleLeft"
	for name_: String in ["PaddleLeft", "PaddleRight"]:
		_parts[name_].basis = _parts.SteeringWheel.basis
	if not crew.on_lever:
		_parts[paddle].basis = _parts.SteeringWheel.basis * Basis(Vector3.FORWARD, (0.10 if paddle == "PaddleRight" else -0.10) * _shift_push)
	_turn("Shifter", Vector3.RIGHT, crew.lever_push * 0.16)
	_turn("Handbrake", Vector3.RIGHT, crew.brake_pull * 0.30)

	if car.wheels[2].grounded and not car.wheels[2].surface in CLEAN:
		dirt = minf(dirt + car.linear_velocity.length() * dt / 9000.0, 1.0)
		if absf(dirt - _shown_dirt) > 0.002:
			_shown_dirt = dirt
			_show_dirt()


func _turn(part: String, axis: Vector3, angle: float) -> void:
	_parts[part].basis = _rest[part] * Basis(axis, angle)
