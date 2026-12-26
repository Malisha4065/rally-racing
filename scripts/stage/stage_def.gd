class_name StageDef
extends Resource
## Recipe for a stage. The same recipe always builds the same road.

enum Biome { FOREST, DESERT, WINTER }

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
	return words + (" and sand" if is_sandy else ", ice and tarmac" if biome == Biome.WINTER else "")


## Every stage in the game.
static func all() -> Array[StageDef]:
	return [StageDef.new(), sunfall_basin(), varnholt_pass()]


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


static func varnholt_pass() -> StageDef:
	var def := StageDef.new()
	def.id = "varnholt_pass"
	def.biome = Biome.WINTER
	def.display_name = "Varnholt Pass"
	def.location = "Mountain pass in midwinter"
	def.seed_value = 11
	def.length = 12000.0
	def.half_width = 3.3
	def.road_surface = Surface.Type.PACKED_SNOW
	def.verge_surface = Surface.Type.SNOW
	var valley := StageZone.mountain(2000.0, 0.012, 170.0, 130.0, 260.0)
	valley.quickness = 2.2
	valley.slowest = 2
	valley.straights = 0.42
	valley.straight = Vector2(70.0, 260.0)
	valley.ice_spacing = 900.0
	var woods := StageZone.mountain(2000.0, 0.058, 150.0, -50.0)
	woods.ice_spacing = 650.0
	var stack := StageZone.hairpins(2000.0, 0.098)
	stack.banks = 0.65
	stack.snowfall = 0.5
	stack.wind = 0.4
	var summit := StageZone.mountain(1500.0, 0.008, 150.0, -190.0, 85.0)
	summit.quickness = 1.8
	summit.slowest = 1
	summit.ice_spacing = 480.0
	summit.banks = 1.0
	summit.snowfall = 1.0
	summit.wind = 1.0
	var descent := StageZone.mountain(3000.0, -0.078, -120.0, 170.0, 130.0)
	descent.crest_spacing = 320.0
	descent.ice_spacing = 420.0
	descent.thaw = 0.55
	descent.banks = 0.6
	descent.snowfall = 0.45
	descent.wind = 0.4
	var village := StageZone.mountain(1500.0, -0.012, 60.0, 40.0, 240.0)
	village.quickness = 0.7
	village.straights = 0.3
	village.straight = Vector2(25.0, 90.0)
	village.crest_spacing = 500.0
	village.ice_spacing = 520.0
	village.banks = 0.4
	village.snowfall = 0.35
	def.zones = [valley, woods, stack, summit, descent, village]
	def.max_gradient = 0.15
	return def
