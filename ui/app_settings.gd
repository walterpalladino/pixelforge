class_name AppSettings
extends RefCounted
## The user's preferences, kept between sessions in "settings.json" in the user
## folder. A missing or unreadable file, or a value out of range, gives the default.
## (Ported in part from TweenVision; M6-07 adds the rest of Preferences here.)

const FILE_NAME: String = "settings.json"
const PAN_SPEED_DEFAULT: float = 1.0
const PAN_SPEED_MIN: float = 0.1
const PAN_SPEED_MAX: float = 3.0

## Tests use their own folder.
static var folder: String = "user://"
## How fast two-finger scrolling on a trackpad or Magic Mouse pans the canvas:
## 1 is the standard speed. Dragging to pan always follows the pointer.
static var pan_speed: float = PAN_SPEED_DEFAULT


static func reset() -> void:
	pan_speed = PAN_SPEED_DEFAULT


static func load_file() -> void:
	reset()
	var path: String = settings_file()
	if not FileAccess.file_exists(path):
		return
	var reader: JsonReader = JsonReader.parse(FileAccess.get_file_as_string(path))
	if reader.has_errors():
		return
	if reader.has("pan_speed"):
		var speed: float = reader.get_float("pan_speed", PAN_SPEED_MIN, PAN_SPEED_MAX)
		if not reader.has_errors():
			pan_speed = speed


## Returns what went wrong, or an empty string.
static func save_file() -> String:
	var path: String = settings_file()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "The preferences could not be saved."
	file.store_string(JsonWriter.write({
		"pan_speed": pan_speed,
	}))
	file.close()
	return ""


static func settings_file() -> String:
	return folder.path_join(FILE_NAME)
