class_name ScaleImageDialog
extends ConfirmationDialog
## Asks for the size to stretch or shrink the whole picture to (Image > Scale
## Image), in pixels or in percent of the current size, keeping its proportions
## unless told not to. Unlike Resize Canvas, the pixels change size: each new
## pixel copies the nearest old one.

signal scale_requested(size: Vector2i)

enum Unit { PIXELS, PERCENT }

## Largest percentage offered (the canvas is still kept within Document.MAX_SIDE).
const MAX_PERCENT: int = 1600

var _width: SpinBox = SpinBox.new()
var _height: SpinBox = SpinBox.new()
var _unit: OptionButton = OptionButton.new()
var _unit_labels: Array[Label] = []
var _keep: CheckBox = CheckBox.new()
var _original: Vector2i = Vector2i(320, 200)
## Set while values are set from code, so the sides do not chase each other.
var _following: bool = false


func _init() -> void:
	title = "Scale Image"
	ok_button_text = "Scale"
	var column: VBoxContainer = VBoxContainer.new()
	var form: GridContainer = GridContainer.new()
	form.columns = 3
	ResizeCanvasDialog.add_size_row(form, "Width", _width)
	ResizeCanvasDialog.add_size_row(form, "Height", _height)
	var units: Label = Label.new()
	units.text = "Units"
	form.add_child(units)
	_unit.name = "Units"
	_unit.add_item("px", Unit.PIXELS)
	_unit.add_item("%", Unit.PERCENT)
	_unit.item_selected.connect(func(_at: int) -> void: _show_unit())
	form.add_child(_unit)
	form.add_child(Control.new())
	column.add_child(form)
	for side: String in ["Width", "Height"]:
		_unit_labels.append(form.get_node(side + "Unit") as Label)
	_keep.name = "KeepProportions"
	_keep.text = "Keep proportions"
	_keep.button_pressed = true
	_keep.toggled.connect(func(on: bool) -> void:
		if on:
			_follow(true))
	column.add_child(_keep)
	for line: String in ["Pixels are copied, not blended.", "Whole-number scales keep them even."]:
		var note: Label = Label.new()
		note.text = line
		column.add_child(note)
	add_child(column)
	_width.value_changed.connect(func(_value: float) -> void: _follow(true))
	_height.value_changed.connect(func(_value: float) -> void: _follow(false))
	confirmed.connect(func() -> void: scale_requested.emit(get_size_choice()))


## Starts from the document's current size, keeping proportions, in the unit
## used last.
func prepare(current: Vector2i) -> void:
	_original = current.max(Vector2i.ONE)
	_keep.button_pressed = true
	set_size_choice(current)


## Shows a size in pixels, in the current unit.
func set_size_choice(choice: Vector2i) -> void:
	_following = true
	if get_unit() == Unit.PERCENT:
		_width.value = 100.0 * choice.x / _original.x
		_height.value = 100.0 * choice.y / _original.y
	else:
		_width.value = choice.x
		_height.value = choice.y
	_following = false


## The size chosen, in pixels, within the sizes a canvas can have.
func get_size_choice() -> Vector2i:
	var chosen: Vector2i = Vector2i(roundi(_width.value), roundi(_height.value))
	if get_unit() == Unit.PERCENT:
		chosen = Vector2i(roundi(_original.x * _width.value / 100.0), roundi(_original.y * _height.value / 100.0))
	return chosen.clamp(Vector2i(Document.MIN_SIDE, Document.MIN_SIDE), Vector2i(Document.MAX_SIDE, Document.MAX_SIDE))


func get_unit() -> Unit:
	return _unit.get_selected_id() as Unit


func set_unit(unit: Unit) -> void:
	_unit.select(_unit.get_item_index(unit))
	_show_unit()


func set_keep_proportions(on: bool) -> void:
	_keep.button_pressed = on


## Sets the fields up for the unit chosen and shows the same size in it.
func _show_unit() -> void:
	var size: Vector2i = _size_in(_unit_shown())
	var percent: bool = get_unit() == Unit.PERCENT
	_following = true
	for spin: SpinBox in [_width, _height]:
		spin.min_value = 1 if percent else Document.MIN_SIDE
		spin.max_value = MAX_PERCENT if percent else Document.MAX_SIDE
	_following = false
	for label: Label in _unit_labels:
		label.text = "%" if percent else "px"
	set_size_choice(size)


## The unit the fields were showing before the choice changed.
func _unit_shown() -> Unit:
	return Unit.PERCENT if _unit_labels[0].text == "%" else Unit.PIXELS


## The fields' size in pixels, read as `unit`.
func _size_in(unit: Unit) -> Vector2i:
	if unit == Unit.PERCENT:
		return Vector2i(roundi(_original.x * _width.value / 100.0), roundi(_original.y * _height.value / 100.0))
	return Vector2i(roundi(_width.value), roundi(_height.value))


## With proportions kept, the other side follows the one changed (the width's
## when `from_width`): the same percentage, or the same ratio in pixels.
func _follow(from_width: bool) -> void:
	if _following or not _keep.button_pressed:
		return
	_following = true
	if get_unit() == Unit.PERCENT:
		if from_width:
			_height.value = _width.value
		else:
			_width.value = _height.value
	elif from_width:
		_height.value = maxi(Document.MIN_SIDE, roundi(_width.value * _original.y / _original.x))
	else:
		_width.value = maxi(Document.MIN_SIDE, roundi(_height.value * _original.x / _original.y))
	_following = false
