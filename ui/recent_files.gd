class_name RecentFiles
extends RefCounted
## File > Open Recent (M6-11): the documents and pictures opened, imported or
## saved lately, newest first, kept in "recent.json" in the user folder. Only the
## app itself writes the file (`keep`), so tests never change the user's list.

const FILE_NAME: String = "recent.json"
const MAX_COUNT: int = 10

## Whether changes are written to the file.
static var keep: bool = false
static var _paths: PackedStringArray = []


static func paths() -> PackedStringArray:
	return _paths.duplicate()


## Puts a file first.
static func add(path: String) -> void:
	var at: int = _paths.find(path)
	if at >= 0:
		_paths.remove_at(at)
	_paths.insert(0, path)
	_paths.resize(mini(_paths.size(), MAX_COUNT))
	_save()


static func remove(path: String) -> void:
	var at: int = _paths.find(path)
	if at >= 0:
		_paths.remove_at(at)
		_save()


static func clear() -> void:
	_paths.clear()
	_save()


## Reads the list; a missing or unreadable file gives an empty one.
static func load_file() -> void:
	_paths.clear()
	var path: String = file_path()
	if not FileAccess.file_exists(path):
		return
	var reader: JsonReader = JsonReader.parse(FileAccess.get_file_as_string(path))
	if reader.has_errors() or not reader.has("recent"):
		return
	var found: PackedStringArray = reader.get_strings("recent", MAX_COUNT)
	if reader.has_errors():
		return
	for one: String in found:
		if not one.is_empty() and not _paths.has(one):
			_paths.append(one)


static func file_path() -> String:
	return AppSettings.folder.path_join(FILE_NAME)


## "Picture.pforge — Pictures": the file's name and its folder's.
static func label_for(path: String) -> String:
	return "%s — %s" % [path.get_file(), path.get_base_dir().get_file()]


static func _save() -> void:
	if not keep:
		return
	var file: FileAccess = FileAccess.open(file_path(), FileAccess.WRITE)
	if file != null:
		file.store_string(JsonWriter.write({"recent": Array(_paths)}))
		file.close()
