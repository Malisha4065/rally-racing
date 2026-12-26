class_name StageZone
extends RefCounted
## A stretch of a stage with a character of its own.

enum Kind { OPEN, CANYON, DUNES, HAIRPINS }

var kind := Kind.OPEN
var length := 1000.0
var quickness := 1.0  ## Higher makes slow corners rarer.
var slowest := 0  ## No corner has a lower pacenote grade than this.
var straights := 0.36  ## Share of the pieces that are straight.
var straight := Vector2(30.0, 220.0)  ## Shortest and longest one in metres.
var crest_spacing := 220.0
var crest_width := 1.0  ## Fast stretches need longer crests.
var wash_spacing := 0.0  ## Metres between dry riverbeds, 0 for none.
var swing := 115.0  ## Degrees the road may turn away from its overall direction.

## Only on mountains: metres climbed per metre of road, how far the land rises
## to the left and right (less than 0 is a drop), and how soon.
var climb := 0.0
var left := 0.0
var right := 0.0
var slope_width := 170.0
var ice_spacing := 0.0  ## Metres between patches of ice, 0 for none.
var thaw := 0.0  ## Share of the road where the snow has melted.
var snowfall := 0.45  ## 0 for none, 1 for thick,
var wind := 0.1  ## and how hard the wind drives it.
var banks := 0.8  ## Height in metres of the snow ploughed to the sides.


static func open(metres: float, washes := 0.0) -> StageZone:
	var zone := StageZone.new()
	zone.length = metres
	zone.quickness = 2.8
	zone.slowest = 2
	zone.straights = 0.46
	zone.straight = Vector2(90.0, 380.0)
	zone.crest_spacing = 230.0
	zone.crest_width = 1.9
	zone.wash_spacing = washes
	return zone


static func canyon(metres: float) -> StageZone:
	var zone := StageZone.new()
	zone.kind = Kind.CANYON
	zone.length = metres
	zone.quickness = 0.8
	zone.straights = 0.24
	zone.straight = Vector2(25.0, 90.0)
	zone.crest_spacing = 330.0
	return zone


static func dunes(metres: float) -> StageZone:
	var zone := StageZone.new()
	zone.kind = Kind.DUNES
	zone.length = metres
	zone.quickness = 1.5
	zone.slowest = 2
	zone.straights = 0.3
	zone.straight = Vector2(50.0, 180.0)
	zone.crest_spacing = 190.0
	zone.crest_width = 1.6
	return zone


## A stretch of a mountain road.
static func mountain(metres: float, gradient: float, left_side: float, right_side: float, width := 170.0) -> StageZone:
	var zone := StageZone.new()
	zone.length = metres
	zone.climb = gradient
	zone.left = left_side
	zone.right = right_side
	zone.slope_width = width
	zone.swing = 80.0
	return zone


## Hairpin after hairpin up a mountainside, joined by slanting straights.
static func hairpins(metres: float, gradient: float) -> StageZone:
	var zone := mountain(metres, gradient, 60.0, 40.0, 320.0)
	zone.kind = Kind.HAIRPINS
	zone.straight = Vector2(85.0, 190.0)
	zone.crest_spacing = 1.0e6
	return zone
