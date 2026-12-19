class_name AppSettings
extends RefCounted
## The user's preferences, kept between sessions in "settings.json" in the user
## folder. A missing or unreadable file, or a value out of range, gives the default
## for that value. Edit > Preferences shows them (PreferencesDialog). The keys of
## the actions are kept apart, in "shortcuts.json" (Actions).
## (Ported in part from TweenVision.)

const FILE_NAME: String = "settings.json"
const MEGABYTE: int = 1024 * 1024
const PAN_SPEED_DEFAULT: float = 1.0
const PAN_SPEED_MIN: float = 0.1
const PAN_SPEED_MAX: float = 3.0
## 0 follows the screen (2 on a Retina display); else 1 to 2.
const UI_SCALE_AUTOMATIC: float = 0.0
const UI_SCALE_MIN: float = 1.0
const UI_SCALE_MAX: float = 2.0
const UNDO_BUDGET_DEFAULT_MB: int = UndoStack.DEFAULT_BUDGET >> 20
const UNDO_BUDGET_MIN_MB: int = 16
const UNDO_BUDGET_MAX_MB: int = 4096
## 0 turns autosave off.
const AUTOSAVE_DEFAULT_MINUTES: int = 2
const AUTOSAVE_MAX_MINUTES: int = 60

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
## The window's content scale: UI_SCALE_AUTOMATIC, or 1 to 2.
static var ui_scale: float = UI_SCALE_AUTOMATIC
## One of AppTheme.names().
static var theme: String = AppTheme.DEFAULT
## The pixel UI font (D-04); off, Godot's own font.
static var pixel_font: bool = true
## Memory for each document's undo steps, in megabytes.
static var undo_budget_mb: int = UNDO_BUDGET_DEFAULT_MB
## Minutes between autosaves (M6-09); 0 for none.
static var autosave_minutes: int = AUTOSAVE_DEFAULT_MINUTES
## Whether to warn, when the Palette opens, that macOS has not allowed Screen
## Recording (the colour picker's eyedropper needs it: ScreenPermission). Off once
## the warning's "Don't show this again" is ticked.
static var screen_recording_warning: bool = true


## What the settings are now, to go back to (see restore()).
class Values:
	extends RefCounted
	var pan_speed: float
	var pixel_grid_color: Color
	var cell_size: Vector2i
	var cell_color: Color
	var ui_scale: float
	var theme: String
	var pixel_font: bool
	var undo_budget_mb: int
	var autosave_minutes: int
	var screen_recording_warning: bool


static func reset() -> void:
	pan_speed = PAN_SPEED_DEFAULT
	pixel_grid_color = GridOverlay.DEFAULT_PIXEL_COLOR
	cell_size = GridOverlay.DEFAULT_CELL_SIZE
	cell_color = GridOverlay.DEFAULT_CELL_COLOR
	ui_scale = UI_SCALE_AUTOMATIC
	theme = AppTheme.DEFAULT
	pixel_font = true
	undo_budget_mb = UNDO_BUDGET_DEFAULT_MB
	autosave_minutes = AUTOSAVE_DEFAULT_MINUTES
	screen_recording_warning = true


static func values() -> Values:
	var now: Values = Values.new()
	now.pan_speed = pan_speed
	now.pixel_grid_color = pixel_grid_color
	now.cell_size = cell_size
	now.cell_color = cell_color
	now.ui_scale = ui_scale
	now.theme = theme
	now.pixel_font = pixel_font
	now.undo_budget_mb = undo_budget_mb
	now.autosave_minutes = autosave_minutes
	now.screen_recording_warning = screen_recording_warning
	return now


static func restore(earlier: Values) -> void:
	pan_speed = earlier.pan_speed
	pixel_grid_color = earlier.pixel_grid_color
	cell_size = earlier.cell_size
	cell_color = earlier.cell_color
	ui_scale = earlier.ui_scale
	theme = earlier.theme
	pixel_font = earlier.pixel_font
	undo_budget_mb = earlier.undo_budget_mb
	autosave_minutes = earlier.autosave_minutes
	screen_recording_warning = earlier.screen_recording_warning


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
	if reader.has("ui_scale"):
		var one: JsonReader = _one(reader, "ui_scale")
		var scale: float = one.get_float("ui_scale", UI_SCALE_AUTOMATIC, UI_SCALE_MAX)
		if not one.has_errors() and (scale == UI_SCALE_AUTOMATIC or scale >= UI_SCALE_MIN):
			ui_scale = scale
	if reader.has("theme"):
		var one: JsonReader = _one(reader, "theme")
		var named: String = one.get_string("theme")
		if not one.has_errors() and AppTheme.names().has(named):
			theme = named
	pixel_font = _bool(reader, "pixel_font", pixel_font)
	screen_recording_warning = _bool(reader, "screen_recording_warning", screen_recording_warning)
	undo_budget_mb = _int(reader, "undo_budget_mb", UNDO_BUDGET_MIN_MB, UNDO_BUDGET_MAX_MB, undo_budget_mb)
	autosave_minutes = _int(reader, "autosave_minutes", 0, AUTOSAVE_MAX_MINUTES, autosave_minutes)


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
		"ui_scale": ui_scale,
		"theme": theme,
		"pixel_font": pixel_font,
		"undo_budget_mb": undo_budget_mb,
		"autosave_minutes": autosave_minutes,
		"screen_recording_warning": screen_recording_warning,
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


## A whole number from `low` to `high`, or `fallback`.
static func _int(reader: JsonReader, key: String, low: int, high: int, fallback: int) -> int:
	if not reader.has(key):
		return fallback
	var one: JsonReader = _one(reader, key)
	var value: int = one.get_int(key, low, high)
	return fallback if one.has_errors() else value


## True or false, or `fallback` when missing or not a boolean.
static func _bool(reader: JsonReader, key: String, fallback: bool) -> bool:
	if not reader.has(key):
		return fallback
	var one: JsonReader = _one(reader, key)
	var on: bool = one.get_bool(key)
	return fallback if one.has_errors() else on


static func _one(reader: JsonReader, key: String) -> JsonReader:
	return JsonReader.of({key: reader.raw()[key]})
