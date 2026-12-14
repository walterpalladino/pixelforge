class_name PaletteFromImageDialog
extends ConfirmationDialog
## Picks up to N colours from a picture (see Quantizer) and, on OK, makes them
## the active palette as one undo step. The preview follows the colour count.

var _session: EditorSession = null
var _picture: Image = null
var _name: String = ""
var _count: SpinBox = SpinBox.new()
var _about: Label = Label.new()
var _preview: SwatchStrip = SwatchStrip.new()


func _init() -> void:
	title = "Palette from Image"
	ok_button_text = "Use Palette"
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = Label.new()
	label.text = "Colours"
	row.add_child(label)
	_count.min_value = Palette.MIN_SIZE
	_count.max_value = Palette.MAX_SIZE
	_count.rounded = true
	_count.value = 16
	_count.value_changed.connect(func(_value: float) -> void: _update_preview())
	row.add_child(_count)
	column.add_child(row)
	_about.name = "About"
	column.add_child(_about)
	_preview.columns = 16
	column.add_child(_preview)


func set_session(session: EditorSession) -> void:
	_session = session


## Shows the picture's colours; the count starts at the active palette's size.
func prepare(picture: Image, palette_name: String) -> void:
	_picture = picture
	_name = palette_name
	_count.set_value_no_signal(_session.document.get_palette().size() if _session != null else 16)
	_update_preview()


func set_count(count: int) -> void:
	_count.set_value_no_signal(count)
	_update_preview()


func get_preview() -> PackedColorArray:
	return _preview.colors


## Makes the previewed colours the active palette. Returns what went wrong, or
## an empty string.
func apply() -> String:
	return _session.palette_from_image(_picture, roundi(_count.value), _name)


func _update_preview() -> void:
	if _picture == null:
		return
	var count: int = roundi(_count.value)
	var exact: PackedColorArray = Quantizer.unique_colors(_picture, count)
	_preview.colors = Quantizer.palette_for(_picture, count)
	if not exact.is_empty():
		_about.text = "The picture has %d colours: all are kept." % exact.size()
	else:
		_about.text = "The picture has more than %d colours: picked by median cut." % count
