class_name Records
## Best run on each stage: the total and the time at each split.

## Goes up when the roads change so much that old times no longer compare. Those
## stay in the file, under their old names.
const ROADS := 2

static var file_path := "user://records.cfg"  ## Tests use a file of their own.


static func key(def: StageDef, car: CarSpec) -> String:
	return "%d-%d%s%s-%s-roads%d" % [def.seed_value, def.length, "-reversed" if def.reversed else "",
			"-snow" if def.biome == StageDef.Biome.WINTER else "", car.model, ROADS]


## Returns {} when the stage has not been finished yet.
static func best(id: String) -> Dictionary:
	var file := ConfigFile.new()
	file.load(file_path)
	return file.get_value("best", id, {})


static func save(id: String, total: float, splits: PackedFloat64Array) -> void:
	var file := ConfigFile.new()
	file.load(file_path)
	file.set_value("best", id, {"total": total, "splits": splits})
	file.save(file_path)


## 462.34 -> "7:42.34"
static func clock(seconds: float, decimals := 2) -> String:
	var scale := pow(10.0, decimals)
	var units := int(floor(seconds * scale + 0.0001))
	var whole := int(units / scale)
	return "%d:%02d.%0*d" % [whole / 60, whole % 60, decimals, units - int(whole * scale)]


static func gap(seconds: float) -> String:
	return "%s%.2f" % ["+" if seconds >= 0.0 else "-", absf(seconds)]
