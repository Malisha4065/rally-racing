class_name Settings
## Remembers options between runs.

static var file_path := "user://settings.cfg"  ## Tests use a file of their own.


static func read(section: String, key: String, fallback: Variant) -> Variant:
	var file := ConfigFile.new()
	file.load(file_path)
	return file.get_value(section, key, fallback)


static func write(section: String, key: String, value: Variant) -> void:
	var file := ConfigFile.new()
	file.load(file_path)
	file.set_value(section, key, value)
	file.save(file_path)
