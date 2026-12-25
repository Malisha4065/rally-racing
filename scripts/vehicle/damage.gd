class_name Damage
extends RefCounted
## What is bent or broken on a car, and what that does to it.
## Every part goes from 0 (perfect) to 1 (wrecked). The car can always limp on.

signal changed

enum Mode { OFF, LOOKS, FULL }

const MODE_NAMES := ["Off", "Looks only", "Full"]
const MAX_DENTS := 8
const HARMLESS := 1.5  ## m/s of speed lost in a knock that does nothing.
const WRECKING := 19.0  ## m/s lost that does the most damage.

var mode := Mode.FULL
var engine := 0.0
var gearbox := 0.0
var steering := 0.0
var body := 0.0
var suspension := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  ## Front-left first.
var pull := 0.0  ## Bent steering pulls to a side: -1 left, 1 right.
var front := 0.0  ## Bodywork at the nose, for the headlights.
var dents: Array[Dictionary] = []  ## {spot, radius, push, strength}


func repair() -> void:
	engine = 0.0
	gearbox = 0.0
	steering = 0.0
	body = 0.0
	front = 0.0
	pull = 0.0
	suspension.fill(0.0)
	dents.clear()
	changed.emit()


func total() -> float:
	return engine + gearbox + steering + body + suspension[0] + suspension[1] + suspension[2] + suspension[3]


## A knock at a point in car space. push is the direction the car was shoved
## and speed how many m/s it lost.
func take(point: Vector3, push: Vector3, speed: float) -> void:
	if mode == Mode.OFF or speed < HARMLESS:
		return
	var force := pow(clampf((speed - HARMLESS) / (WRECKING - HARMLESS), 0.0, 1.0), 0.85)
	var corner := (0 if point.z < 0.0 else 2) + (0 if point.x < 0.0 else 1)
	if push.y > 0.7 and point.y < 0.8:
		# Bottomed out on the ground.
		suspension[corner] = minf(suspension[corner] + force * 0.25, 1.0)
		gearbox = minf(gearbox + force * 0.15, 1.0)
		changed.emit()
		return
	var from_front := clampf(push.z, 0.0, 1.0)
	if point.z < -0.9:
		engine = minf(engine + force * 0.62 * (0.3 + 0.7 * from_front), 1.0)
		steering = minf(steering + force * 0.45, 1.0)
		gearbox = minf(gearbox + force * 0.2, 1.0)
		front = minf(front + force, 1.0)
		var side := signf(point.x) if absf(point.x) > 0.15 else (1.0 if randf() < 0.5 else -1.0)
		pull = clampf(pull + side * force, -1.0, 1.0)
	if absf(point.x) > 0.45:
		suspension[corner] = minf(suspension[corner] + force * 0.55, 1.0)
	body = minf(body + force * 0.5, 1.0)
	_dent(point, push, force)
	changed.emit()


func _dent(point: Vector3, push: Vector3, force: float) -> void:
	var dent := {
		"spot": point, "radius": 0.45 + 0.4 * force,
		"push": push * (0.05 + 0.27 * force), "strength": 0.25 + 0.75 * force,
	}
	# A new knock close to an old one makes that dent worse.
	for old in dents:
		if old.spot.distance_to(point) < 0.35:
			if dent.strength > old.strength:
				old.merge(dent, true)
			else:
				old.strength = minf(old.strength + 0.1, 1.0)
				old.push = (old.push + dent.push * 0.4).limit_length(0.34)
			return
	if dents.size() >= MAX_DENTS:
		dents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.strength > b.strength)
		dents.pop_back()
	dents.append(dent)


# --- Effects on the car -----------------------------------------------------

func _felt(amount: float) -> float:
	return amount if mode == Mode.FULL else 0.0


## Share of engine power left.
func power() -> float:
	return 1.0 - 0.5 * _felt(engine)


## True when the engine coughs often enough to notice.
func misfires() -> bool:
	return _felt(engine) > 0.55


func shift_slowness() -> float:
	return 1.0 + 3.0 * _felt(gearbox)


## Turns what the driver asks for into what bent steering delivers.
func steer(wanted: float) -> float:
	var bent := _felt(steering)
	return clampf(wanted * (1.0 - 0.25 * bent) + pull * bent * 0.13, -1.0, 1.0)


func grip(wheel: int) -> float:
	return 1.0 - 0.28 * _felt(suspension[wheel])


func damping(wheel: int) -> float:
	return 1.0 - 0.45 * _felt(suspension[wheel])
