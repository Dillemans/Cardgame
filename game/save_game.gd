class_name SaveGame
## Keeps the current battle on disk.

static var path := "user://battle.save"


static func store(b: Battle) -> void:
	# Write to a second file first, so a crash halfway cannot damage the save.
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		push_error("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_var(b.to_data())
	file.close()
	var error := DirAccess.rename_absolute(path + ".tmp", path)
	if error != OK:
		push_error("Could not save: %s" % error_string(error))


## Returns null if there is no battle that can be continued.
static func restore() -> Battle:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8:
		return null
	var data = file.get_var()
	if data is Dictionary and data.get("version") == Battle.SAVE_VERSION:
		return Battle.from_data(data)
	return null


static func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
