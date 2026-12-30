class_name GroundShade
extends Node3D
## Darkens the ground under the car and round each tyre, where little light from
## the sky gets in. Without it the car seems to float.

const CAR_LAYER := 2  ## Keeps the shade off the car itself.
const DEEP := 0.72  ## Under the middle of the car,
const AT_TYRE := 0.80  ## and where the rubber meets the ground.
const REACH := 0.42  ## Metres past the sides of the car.

static var _under: ImageTexture
static var _spot: ImageTexture

var _car: Car
var _body := Decal.new()
var _tyres: Array[Decal] = []


func _init(car: Car) -> void:
	_car = car
	if _under == null:
		_under = _picture(0.30, 0.17)
		_spot = _picture(1.0, 1.0)
	var size := car.spec.body_size
	_body.texture_albedo = _under
	_body.size = Vector3(size.x + REACH * 2.0, 0.9, size.z + REACH * 2.0)
	add_child(_body)
	for i in 4:
		var tyre := Decal.new()
		tyre.texture_albedo = _spot
		tyre.size = Vector3(car.spec.wheel_width * 2.5, 0.3, car.spec.wheel_radius * 2.7)
		add_child(tyre)
		_tyres.append(tyre)
	for each: Decal in [_body] + _tyres:
		each.cull_mask = 1
		each.upper_fade = 0.4
		each.lower_fade = 0.4
		each.normal_fade = 0.35
		each.distance_fade_enabled = true
		each.distance_fade_begin = 60.0
		each.distance_fade_length = 30.0


## Black, solid in the middle and soft over a share of the width and length.
func _picture(soft_x: float, soft_z: float) -> ImageTexture:
	var wide := 64
	var image := Image.create_empty(wide, wide, true, Image.FORMAT_RGBA8)
	for y in wide:
		for x in wide:
			var at := (Vector2(x, y) + Vector2.ONE * 0.5) / wide * 2.0 - Vector2.ONE
			var past := Vector2(maxf(absf(at.x) - (1.0 - soft_x * 1.0), 0.0) / soft_x, maxf(absf(at.y) - (1.0 - soft_z), 0.0) / soft_z)
			image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 1.0 - smoothstep(0.0, 1.0, past.length())))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Follows the wheels, and fades when the car is in the air.
func _physics_process(_dt: float) -> void:
	var down := 0.0
	for i in 4:
		var wheel := _car.wheels[i]
		var near := 1.0 if wheel.grounded else 0.0
		down += near * 0.25
		_tyres[i].position = wheel.hub.position + Vector3.DOWN * _car.spec.wheel_radius
		_tyres[i].basis = Basis(Vector3.UP, wheel.hub.basis.get_euler().y)
		_tyres[i].modulate.a = move_toward(_tyres[i].modulate.a, AT_TYRE * near, 0.08)
	_body.modulate.a = move_toward(_body.modulate.a, DEEP * down, 0.04)
