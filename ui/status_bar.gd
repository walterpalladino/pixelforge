class_name StatusBar
extends PanelContainer
## The line at the bottom of the window (M6-03): the pixel under the pointer, the
## palette index there (the top visible layer's, as the eyedropper picks it) with
## that entry's colour, what breaks the document's retro target there (or how many
## places do, M7-02), the zoom, and the selection's size. Its height stays the
## same whatever it shows. It keeps clear of the window's rounded corners on macOS.

const SWATCH: Vector2 = Vector2(12.0, 12.0)
const GAP: int = 16
## Space added inside the bar's own frame: at the sides, clear of the window's
## rounded corners, and under the text, above the window's bottom edge.
const SIDE_MARGIN: int = 10
const BOTTOM_MARGIN: int = 2
## How long a strict mode refusal stays on show.
const REFUSAL_SECONDS: float = 2.0

var _session: EditorSession = null
var _cursor: Label = Label.new()
var _index: Label = Label.new()
var _swatch: ColorRect = ColorRect.new()
var _color: Label = Label.new()
var _zoom: Label = Label.new()
var _selection: Label = Label.new()
var _clash: Label = Label.new()
## Keeps a strict mode refusal on show for a moment (M7-03).
var _refusal: Timer = Timer.new()
var _pixel: Vector2i = Vector2i(-1, -1)
var _inside: bool = false
var _row: HBoxContainer = HBoxContainer.new()


func _init() -> void:
	name = "StatusBar"
	theme_type_variation = &"Strip"
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", SIDE_MARGIN)
	margin.add_theme_constant_override("margin_right", SIDE_MARGIN)
	margin.add_theme_constant_override("margin_bottom", BOTTOM_MARGIN)
	add_child(margin)
	var row: HBoxContainer = _row
	row.name = "Row"
	row.add_theme_constant_override("separation", GAP)
	margin.add_child(row)
	_cursor.name = "Cursor"
	_cursor.custom_minimum_size = Vector2(90.0, 0.0)
	_cursor.tooltip_text = "Pixel under the pointer (x, y)"
	row.add_child(_cursor)
	var color_part: HBoxContainer = HBoxContainer.new()
	color_part.add_theme_constant_override("separation", 4)
	_index.name = "Index"
	_index.custom_minimum_size = Vector2(80.0, 0.0)
	_index.tooltip_text = "Palette index under the pointer, on the top visible layer"
	color_part.add_child(_index)
	_swatch.name = "Swatch"
	_swatch.custom_minimum_size = SWATCH
	_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_part.add_child(_swatch)
	_color.name = "Color"
	_color.custom_minimum_size = Vector2(70.0, 0.0)
	_color.tooltip_text = "That entry's colour in the palette (red, green, blue)"
	color_part.add_child(_color)
	row.add_child(color_part)
	# Takes the room left, cut short if it must: the tooltip has all of it.
	_clash.name = "Clash"
	_clash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clash.clip_text = true
	_clash.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_clash)
	_refusal.name = "Refusal"
	_refusal.one_shot = true
	_refusal.wait_time = REFUSAL_SECONDS
	_refusal.timeout.connect(show_clash)
	add_child(_refusal)
	_selection.name = "Selection"
	_selection.tooltip_text = "Size of the selection"
	row.add_child(_selection)
	_zoom.name = "Zoom"
	_zoom.tooltip_text = "Zoom"
	row.add_child(_zoom)
	for label: Label in [_cursor, _index, _color, _clash, _selection, _zoom]:
		label.mouse_filter = Control.MOUSE_FILTER_PASS
	show_cursor(Vector2i(-1, -1), false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_fix_height()


## As tall as the swatch or a line of text, whichever is taller, shown or not.
func _fix_height() -> void:
	var font: Font = get_theme_default_font()
	var line: float = font.get_height(get_theme_default_font_size()) if font != null else 0.0
	_row.custom_minimum_size = Vector2(0.0, maxf(SWATCH.y, ceilf(line)))


func set_session(session: EditorSession) -> void:
	_session = session
	session.selection_changed.connect(show_selection)
	session.document_changed.connect(_on_document_changed)
	session.clashes.changed.connect(show_clash)
	session.attributes.changed.connect(show_clash)
	session.strict_refused.connect(show_refusal)
	_on_document_changed()


## The pointer moved over the canvas; `inside` is false off the picture.
func show_cursor(pixel: Vector2i, inside: bool) -> void:
	_pixel = pixel
	_inside = inside
	_cursor.text = "%d, %d" % [pixel.x, pixel.y] if inside else ""
	_show_index()
	show_clash()


## Strict mode refused a write: says why for a moment, in place of the clashes.
func show_refusal(message: String) -> void:
	_clash.text = "Strict: " + message
	_clash.tooltip_text = _clash.text
	if _refusal.is_inside_tree():
		_refusal.start()


## Whether a strict mode refusal is on show.
func is_showing_refusal() -> bool:
	return not _refusal.is_stopped()


## What breaks the target under the pointer; else, with an attribute view shown
## (M7-05) or the Attribute tool chosen (M7-08), the values of the cell under the
## pointer; elsewhere, how many places
## break the target.
func show_clash() -> void:
	if is_showing_refusal():
		return
	var tracker: ClashTracker = _session.clashes if _session != null else null
	var text: String = ""
	if tracker != null and tracker.has_target():
		var here: TargetClash = tracker.clash_at(_pixel) if _inside else null
		var values: String = _session.describe_attributes(_pixel) if _inside else ""
		if here != null:
			text = here.message
		elif not values.is_empty():
			text = values
		else:
			var count: int = tracker.count()
			text = "" if count == 0 else ("1 clash" if count == 1 else "%d clashes" % count)
	_clash.text = text
	_clash.tooltip_text = text


func show_zoom(zoom: int) -> void:
	_zoom.text = "%d×" % zoom


func show_selection() -> void:
	var mask: SelectionMask = _session.outline_mask() if _session != null else null
	if mask == null:
		_selection.text = ""
		return
	var bounds: Rect2i = mask.bounds()
	_selection.text = "Selection %d×%d" % [bounds.size.x, bounds.size.y]


func _on_document_changed() -> void:
	var document: Document = _session.document
	if not document.layer_pixels_changed.is_connected(_on_pixels_changed):
		document.layer_pixels_changed.connect(_on_pixels_changed)
	if not document.palette_changed.is_connected(_show_index):
		document.palette_changed.connect(_show_index)
	show_selection()
	_show_index()


func _on_pixels_changed(_layer: Layer, _rect: Rect2i) -> void:
	_show_index()


func _show_index() -> void:
	var index: int = -1
	if _session != null and _inside:
		index = EyedropperTool.index_at(_session.document, _pixel)
	_swatch.visible = index >= 0
	if index < 0:
		_index.text = "Index -" if _inside else ""
		_color.text = ""
		return
	var palette: Palette = _session.document.get_palette()
	var color: Color = palette.get_color(index) if index < palette.size() else Color.BLACK
	_index.text = "Index %d" % index
	_swatch.color = color
	_color.text = "%d %d %d" % [color.r8, color.g8, color.b8]
