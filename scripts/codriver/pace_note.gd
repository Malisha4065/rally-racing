class_name PaceNote
extends RefCounted
## One instruction from the codriver.

enum Kind { CORNER, CREST, JUMP, FINISH, DIP, SAND, ICE, GALLERY }

## There is no clip for these yet: the codriver says "caution", and the card on
## screen tells what it is.
const UNSPOKEN := [Kind.DIP, Kind.SAND, Kind.ICE, Kind.GALLERY]

var kind := Kind.CORNER
var at := 0.0  ## Where it begins, in metres along the road.
var end := 0.0
var direction := 1  ## 1 = right, -1 = left
var grade := 6  ## 0 is a hairpin, 6 is almost flat out.
var length := 0  ## -1 = short, 1 = long
var changes := PackedInt32Array()  ## Grades the corner tightens or opens to.
var over_crest := false
var caution := false
## Said between this note and the next: "into", "and" or a distance.
var link := ""


func tightest() -> int:
	var result := grade
	for change in changes:
		result = mini(result, change)
	return result


## True when the next note follows so closely that both are one instruction.
func runs_on() -> bool:
	return link == "into" or link == "and"


## Names of the voice clips for this note, without the link.
func words() -> PackedStringArray:
	var result := PackedStringArray()
	if caution or kind in UNSPOKEN:
		result.append("caution")
	match kind:
		Kind.CREST: result.append("crest")
		Kind.JUMP: result.append("jump")
		Kind.FINISH: result.append("finish")
		Kind.CORNER:
			var clip := "%s_%d" % ["right" if direction > 0 else "left", grade]
			result.append(clip + ("_long" if length > 0 else "_short" if length < 0 else ""))
			var last := grade
			for change in changes:
				result.append("%s_%d" % ["tightens" if change < last else "opens", change])
				last = change
			if over_crest:
				result.append("over_crest")
	return result
