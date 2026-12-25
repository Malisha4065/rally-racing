class_name StageZone
extends RefCounted
## A stretch of a stage with a character of its own.

enum Kind { OPEN, CANYON, DUNES }

var kind := Kind.OPEN
var length := 1000.0
var quickness := 1.0  ## Higher makes slow corners rarer.
var slowest := 0  ## No corner has a lower pacenote grade than this.
var straights := 0.36  ## Share of the pieces that are straight.
var straight := Vector2(30.0, 220.0)  ## Shortest and longest one in metres.
var crest_spacing := 220.0
var crest_width := 1.0  ## Fast stretches need longer crests.
var wash_spacing := 0.0  ## Metres between dry riverbeds, 0 for none.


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
