class_name StageDef
extends Resource
## Recipe for a stage. The same recipe always builds the same road.

enum Biome { FOREST, DESERT }

@export var id := "hollow_pines"
@export var biome := Biome.FOREST
@export var display_name := "Hollow Pines"
@export var location := "Pine forest"
@export var seed_value := 4065
@export var length := 10000.0
@export var reversed := false

@export_group("Road")
@export var half_width := 3.1
@export var road_surface := Surface.Type.GRAVEL
@export var verge_surface := Surface.Type.GRASS
## 0 = flowing and fast, 1 = tight and technical.
@export_range(0.0, 1.0) var twistiness := 0.4
@export var crest_spacing := 260.0
## Stretches with their own character, in driving order. The last one runs on
## to the end. Without any, the whole road follows the settings above.
var zones: Array[StageZone] = []

@export_group("Terrain")
@export var hill_height := 60.0
@export var hill_size := 1100.0
@export var max_gradient := 0.13


## What the road is made of, in words.
func surface_words() -> String:
	var words: String = Surface.DATA[road_surface].name.to_lower()
	var is_sandy := zones.any(func(zone: StageZone) -> bool: return zone.kind == StageZone.Kind.DUNES)
	return words + (" and sand" if is_sandy else "")


## Every stage in the game.
static func all() -> Array[StageDef]:
	return [StageDef.new(), sunfall_basin()]


## The stage with that id, or the first one.
static func find(wanted: String) -> StageDef:
	for def in all():
		if def.id == wanted:
			return def
	return all()[0]


static func sunfall_basin() -> StageDef:
	var def := StageDef.new()
	def.id = "sunfall_basin"
	def.biome = Biome.DESERT
	def.display_name = "Sunfall Basin"
	def.location = "Canyon desert"
	def.seed_value = 7102
	def.length = 12000.0
	def.half_width = 3.6
	def.verge_surface = Surface.Type.SAND
	def.zones = [
		StageZone.open(2500.0, 700.0),  # Flat out across the basin,
		StageZone.canyon(2200.0),  # between the walls,
		StageZone.dunes(2700.0),  # over the sand sea,
		StageZone.open(2300.0, 420.0),  # through the dry riverbeds,
		StageZone.canyon(1200.0),  # a last narrow pass
		StageZone.open(1500.0),  # and a sprint to the finish.
	]
	def.hill_height = 34.0
	def.hill_size = 950.0
	def.max_gradient = 0.11
	return def
