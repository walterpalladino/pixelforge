class_name AppSettings
extends RefCounted
## The user's preferences, kept between sessions in "settings.json" in the user
## folder. A missing or unreadable file, or a value out of range, gives the default
## for that value. Edit > Preferences shows them (PreferencesDialog).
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
## The pixel grid's line colour.
static var pixel_grid_color: Color = GridOverlay.DEFAULT_PIXEL_COLOR
## The cell grid (View > Cell Grid): cell size in pixels, and line colour.
static var cell_size: Vector2i = GridOverlay.DEFAULT_CELL_SIZE
static var cell_color: Color = GridOverlay.DEFAULT_CELL_COLOR


## What the settings are now, to go back to (see restore()).
class Values:
	extends RefCounted
	var pan_speed: float
	var pixel_grid_color: Color
	var cell_size: Vector2i
	var cell_color: Color


static func reset() -> void:
	pan_speed = PAN_SPEED_DEFAULT
	pixel_grid_color = GridOverlay.DEFAULT_PIXEL_COLOR
	cell_size = GridOverlay.DEFAULT_CELL_SIZE
	cell_color = GridOverlay.DEFAULT_CELL_COLOR


static func values() -> Values:
	var now: Values = Values.new()
	now.pan_speed = pan_speed
	now.pixel_grid_color = pixel_grid_color
	now.cell_size = cell_size
	now.cell_color = cell_color
	return now


static func restore(earlier: Values) -> void:
	pan_speed = earlier.pan_speed
	pixel_grid_color = earlier.pixel_grid_color
	cell_size = earlier.cell_size
	cell_color = earlier.cell_color


static func load_file() -> void:
	reset()
	var path: String = settings_file()
	if not FileAccess.file_exists(path):
		return
	var reader: JsonReader = JsonReader.parse(FileAccess.get_file_as_string(path))
	if reader.has_errors():
		return
	# Each value on its own reader, so one bad value spoils only itself.
	if reader.has("pan_speed"):
		var one: JsonReader = _one(reader, "pan_speed")
		var speed: float = one.get_float("pan_speed", PAN_SPEED_MIN, PAN_SPEED_MAX)
		if not one.has_errors():
			pan_speed = speed
	pixel_grid_color = _color(reader, "pixel_grid_color", pixel_grid_color)
	cell_color = _color(reader, "cell_color", cell_color)
	if reader.has("cell_size"):
		var sides: PackedFloat64Array = _one(reader, "cell_size").get_floats("cell_size", 2, GridOverlay.MAX_CELL_SIDE)
		if sides.size() == 2 and sides[0] >= 1.0 and sides[1] >= 1.0 and sides[0] == floorf(sides[0]) \
				and sides[1] == floorf(sides[1]):
			cell_size = Vector2i(int(sides[0]), int(sides[1]))


## Returns what went wrong, or an empty string.
static func save_file() -> String:
	var path: String = settings_file()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "The preferences could not be saved."
	file.store_string(JsonWriter.write({
		"pan_speed": pan_speed,
		"pixel_grid_color": pixel_grid_color.to_html(true),
		"cell_size": [cell_size.x, cell_size.y],
		"cell_color": cell_color.to_html(true),
	}))
	file.close()
	return ""


static func settings_file() -> String:
	return folder.path_join(FILE_NAME)


## A colour written as "rrggbbaa", or `fallback` when missing or not a colour.
static func _color(reader: JsonReader, key: String, fallback: Color) -> Color:
	if not reader.has(key):
		return fallback
	var one: JsonReader = _one(reader, key)
	var code: String = one.get_string(key)
	if one.has_errors() or code.length() != 8 or not code.is_valid_hex_number():
		return fallback
	return Color.html(code)


static func _one(reader: JsonReader, key: String) -> JsonReader:
	return JsonReader.of({key: reader.raw()[key]})
