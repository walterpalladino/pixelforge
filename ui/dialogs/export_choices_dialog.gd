class_name ExportChoicesDialog
extends ConfirmationDialog
## Asked before an indexed export that cannot keep everything:
## - the document blends palettes (M5-17): bake the blend (each frame in the
##   colours of its time) or use one of the document's palettes throughout;
## - the file cannot keep transparent pixels (M5-16: BMP, PCX, or PNG and GIF with
##   all 256 entries in use): which index fills them, by default the background.
## prepare() says whether there is anything to ask.

const SWATCH: Vector2 = Vector2(18.0, 18.0)
## Width of the dialog's contents; the notes wrap at it.
const WIDTH: float = 360.0

var _session: EditorSession = null
var _format: PictureFile.Format = PictureFile.Format.PNG
var _blend_note: Label = Label.new()
var _palette: OptionButton = OptionButton.new()
var _palette_row: HBoxContainer = HBoxContainer.new()
var _fill_note: Label = Label.new()
var _fill: SpinBox = SpinBox.new()
var _fill_swatch: ColorRect = ColorRect.new()
var _fill_row: HBoxContainer = HBoxContainer.new()


func _init() -> void:
	title = "Export Choices"
	ok_button_text = "Export"
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(column)
	for note: Label in [_blend_note, _fill_note]:
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size = Vector2(WIDTH, 0.0)
	_blend_note.name = "BlendNote"
	_fill_note.name = "FillNote"
	_palette.name = "Palette"
	_fill.name = "FillIndex"
	_fill_swatch.name = "FillSwatch"
	column.add_child(_blend_note)
	_add_row(_palette_row, "Palette", _palette)
	column.add_child(_palette_row)
	column.add_child(_fill_note)
	_add_row(_fill_row, "Fill with index", _fill)
	_fill_swatch.custom_minimum_size = SWATCH
	_fill_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fill_row.add_child(_fill_swatch)
	column.add_child(_fill_row)
	_fill.rounded = true
	_fill.min_value = 0
	_palette.item_selected.connect(func(_at: int) -> void: _update())
	_fill.value_changed.connect(func(_value: float) -> void: _show_fill())


## Sets the dialog up for exporting the session's document as a `format` file
## (animated GIFs are GIF). Returns whether there is anything to ask.
func prepare(session: EditorSession, format: PictureFile.Format) -> bool:
	_session = session
	_format = format
	var document: Document = session.document
	_palette.clear()
	# Item ids are the palette number + 1, so BAKED (-1) is id 0.
	_palette.add_item("Blended, as shown", PictureExport.BAKED + 1)
	for at: int in document.palette_count():
		_palette.add_item(document.get_palette_at(at).name, at + 1)
	_palette.select(0)
	_blend_note.text = "The document blends palettes, but an indexed file holds one palette per frame. " \
		+ "Bake the blend into the colours, or use one palette and leave the blend out."
	var blends: bool = session.export_blends()
	_blend_note.visible = blends
	_palette_row.visible = blends
	_fill.set_value_no_signal(float(document.background_index))
	_update()
	reset_size()
	return blends or _fill_row.visible


## The palette chosen: PictureExport.BAKED, or a document palette's number.
func get_palette() -> int:
	return _palette.get_selected_id() - 1


func set_palette(palette: int) -> void:
	_palette.select(_palette.get_item_index(palette + 1))
	_update()


func get_fill_index() -> int:
	return roundi(_fill.value)


func set_fill_index(index: int) -> void:
	_fill.value = index


func is_filling() -> bool:
	return _fill_row.visible


func _update() -> void:
	var reason: String = _session.export_fill_reason(_format, get_palette())
	_fill_note.text = reason + " Pick the index that fills them."
	_fill_note.visible = not reason.is_empty()
	_fill_row.visible = not reason.is_empty()
	_fill.max_value = _shown_palette().size() - 1
	_show_fill()
	reset_size()


func _show_fill() -> void:
	var palette: Palette = _shown_palette()
	var index: int = get_fill_index()
	_fill_swatch.color = palette.get_color(index) if index < palette.size() else Color.BLACK
	_fill.tooltip_text = "Index %d" % index + (" (the background)" if index == _session.document.background_index else "")


func _shown_palette() -> Palette:
	var palette: int = get_palette()
	return _session.document.get_palette() if palette == PictureExport.BAKED else _session.document.get_palette_at(palette)


static func _add_row(row: HBoxContainer, text: String, control: Control) -> void:
	var label: Label = Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(130.0, 0.0)
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
