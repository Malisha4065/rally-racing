class_name DashDisplay
extends Control
## The digital display behind the steering wheel, with the codriver's trip
## computer drawn below it on the same picture.

const SIZE := Vector2i(640, 624)
const DASH_HEIGHT := 340.0
const REFRESH := 1.0 / 30.0  ## Seconds between pictures.
const AMBER := Color(1.0, 0.62, 0.1)
const COOL := Color(0.45, 0.85, 0.95)
const DIM := Color(0.56, 0.62, 0.66)
const GREEN := Color(0.30, 0.92, 0.72)

var car: Car
var stage_distance := 0.0
var _font := FontVariation.new()
var _oil := 88.0
var _shown_speed := 0.0
var _trip := 0.0  ## Metres driven.
var _top := 0.0
var _wait := 0.0


func _init() -> void:
	size = SIZE
	# Small print has to stay readable from the driver's seat.
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.5


func _process(dt: float) -> void:
	_oil = lerpf(_oil, 92.0 + car.drivetrain.rpm() * 0.0028, dt * 0.05)
	_shown_speed = lerpf(_shown_speed, absf(car.wheels[2].spin + car.wheels[3].spin) * 0.5 * car.spec.wheel_radius * 3.6,
			1.0 - exp(-dt * 12.0))
	_trip += absf(car.forward_speed()) * dt
	_top = maxf(_top, car.forward_speed() * 3.6)
	_wait -= dt
	if _wait <= 0.0:
		# Real ones are no quicker either.
		_wait = maxf(_wait + REFRESH, 0.0)
		queue_redraw()
		(get_viewport() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw() -> void:
	var rpm := car.drivetrain.rpm()
	var redline := car.spec.redline_rpm
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.010, 0.012))

	# Shift lights fill from green to red, then flash blue at the limit.
	var lit := int(remap(rpm, redline * 0.55, redline * 0.95, 0.0, 12.0))
	var flash := rpm > redline * 0.955 and Time.get_ticks_msec() % 120 < 60
	for i in 12:
		var color := Color(0.1, 0.9, 0.2) if i < 5 else Color(1.0, 0.8, 0.05) if i < 9 else Color(1.0, 0.1, 0.05)
		if flash:
			color = Color(0.2, 0.45, 1.0)
		elif i >= lit:
			color = Color(0.06, 0.07, 0.075)
		draw_circle(Vector2(56 + i * 48, 26), 14, color)

	# Rev bar.
	var bar := Rect2(24, 54, 592, 44)
	draw_rect(bar, Color(0.05, 0.06, 0.065))
	# The bar ends at the next whole thousand above the red line.
	var most := ceilf(redline / 1000.0 + 0.5) * 1000.0
	var share := clampf(rpm / most, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)),
			Color(1.0, 0.16, 0.08) if rpm > redline * 0.93 else COOL)
	draw_rect(Rect2(bar.position.x + bar.size.x * redline / most, 54, 4, 44), Color(1, 0.1, 0.05))
	for k in range(1, int(most / 1000.0)):
		_text(str(k), Vector2(24 + 592 * k * 1000.0 / most, 124), 26, DIM, true)

	var gear := car.drivetrain.gear
	_text("R" if gear < 0 else "N" if gear == 0 else str(gear), Vector2(320, 268), 168, AMBER, true)
	_text("%d" % roundi(_shown_speed), Vector2(112, 212), 74, Color.WHITE, true)
	_text("km/h", Vector2(112, 248), 32, DIM, true)
	_text("%.2f" % (maxf(stage_distance, 0.0) / 1000.0), Vector2(528, 212), 58, Color.WHITE, true)
	_text("km", Vector2(528, 248), 32, DIM, true)

	draw_line(Vector2(24, 286), Vector2(616, 286), Color(0.15, 0.17, 0.18), 2.0)
	var running := car.drivetrain.running
	_text("OIL %d" % roundi(_oil), Vector2(88, 326), 35, COOL if _oil < 118 else Color.RED, true)
	var second := "BOOST %.1f" % (car.drivetrain.boost * 1.5) if car.spec.turbo_share > 0.0 else "WATER %d" % roundi(_oil * 0.93)
	_text(second, Vector2(302, 326), 35, COOL, true)
	_text("RUN" if running else "STALL", Vector2(540, 326), 35, COOL if running else Color.RED, true)
	_draw_trip()


func _draw_trip() -> void:
	draw_rect(Rect2(0, DASH_HEIGHT, 640, 284), Color(0.004, 0.030, 0.028))
	_text("STAGE km", Vector2(170, 392), 40, DIM, true)
	_text("TRIP km", Vector2(470, 392), 40, DIM, true)
	_text("%05.2f" % (maxf(stage_distance, 0.0) / 1000.0), Vector2(170, 500), 92, GREEN, true)
	_text("%05.2f" % fmod(_trip / 1000.0, 100.0), Vector2(470, 500), 92, GREEN, true)
	draw_line(Vector2(24, 542), Vector2(616, 542), Color(0.08, 0.22, 0.19), 2.0)
	_text("TOP %d km/h" % roundi(_top), Vector2(190, 596), 44, GREEN, true)
	_text("CAR " + car.spec.number, Vector2(510, 596), 44, GREEN, true)


func _text(words: String, at: Vector2, font_size: int, color: Color, centred := false) -> void:
	if centred:
		at.x -= _font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5
	draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
