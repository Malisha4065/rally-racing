class_name Stage
extends Node3D
## A complete stage: road, terrain and queries about where the car is on it.

const LOADING_SLICE := 60  ## Milliseconds of loading work per frame, or more
const LONGEST_SLICE := 400  ## when the window is only drawn now and then.

var def: StageDef
var path: StagePath
var terrain: Terrain
var road: Road
var forest: Forest
var ground: GroundMaterial
var progress := 0.0  ## Metres along the road, including the run-up.


func _init(stage_def: StageDef) -> void:
	def = stage_def
	path = StagePath.new(def)
	ground = GroundMaterial.new(def)
	if DaySky.SUNS.has(def.biome):
		ground.set_shade(SunShade.new(path, DaySky.to_sun(def.biome)))
	if path.plan:
		ground.set_plan(path.plan)
	terrain = Terrain.new(path, ground)
	road = Road.new(path, ground)
	add_child(terrain)
	add_child(road)
	match def.biome:
		StageDef.Biome.DESERT: forest = DesertScenery.new(path)
		StageDef.Biome.WINTER: forest = WinterScenery.new(path)
		_: forest = Forest.new(path)
	add_child(forest)
	add_child(StageMarkers.new(path))
	if path.plan:
		add_child(PassBuildings.new(path))
	progress = path.start_distance()


func stream(viewer: Vector3) -> void:
	var place := path.locate(viewer.x, viewer.z)
	if place.x < 32.0:
		progress = place.y * StagePath.SPACING
	terrain.stream(viewer)
	road.stream(progress)
	forest.stream(viewer)


## True when the ground around a road position can hold a car.
func is_ready_at(distance: float) -> bool:
	return road.is_ready_at(distance) and road.is_ready_at(distance + 60.0) \
			and terrain.is_ready_at(path.sample(distance))


## Loads everything needed to start at a distance along the road.
func load_around(distance: float) -> void:
	progress = distance
	var viewer := path.sample(distance)
	_hurry(true)
	# Works for a slice of time per frame, not a number of pieces, so a slow or
	# hidden window does not make loading take many times longer.
	var waited := 0
	while not _is_loaded_around(distance, viewer):
		var slice_end := Time.get_ticks_msec() + clampi(waited, LOADING_SLICE, LONGEST_SLICE)
		while Time.get_ticks_msec() < slice_end and not _is_loaded_around(distance, viewer):
			stream(viewer)
			OS.delay_msec(1)
		waited = Time.get_ticks_msec()
		await get_tree().process_frame
		waited = Time.get_ticks_msec() - waited
	_hurry(false)


func _is_loaded_around(distance: float, viewer: Vector3) -> bool:
	return is_ready_at(distance) and terrain.is_settled() and forest.is_ready_near(viewer)


func _hurry(on: bool) -> void:
	terrain.hurry = on
	road.hurry = on
	forest.hurry = on


## Tells a car what it drives on here, and gives it the right tyres.
func prepare(car: Car) -> void:
	car.surface_lookup = path.surface_at
	if def.biome == StageDef.Biome.WINTER:
		car.fit_studs()
		car.add_child(Snowbanks.new(car, path))


func start_pose() -> Transform3D:
	return pose_at(path.start_distance())


func pose_at(distance: float) -> Transform3D:
	var pose := path.pose(distance)
	pose.origin.y += 0.12
	return pose


func stage_distance() -> float:
	return progress - path.start_distance()
