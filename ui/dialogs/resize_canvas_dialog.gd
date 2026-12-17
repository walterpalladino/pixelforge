class_name ResizeCanvasDialog
extends ConfirmationDialog
## Asks for a new canvas size and which part of the picture stays put (a 3×3 anchor).
## The pixels keep their size: the canvas grows with clear pixels or is cut. To
## stretch the picture instead, see ScaleImageDialog.

signal resize_requested(size: Vector2i, anchor: Vector2i)

## The anchor buttons' pixel icons, row by row from the top left.
const ANCHOR_ICONS: Array[StringName] = [&"anchor_nw", &"anchor_n", &"anchor_ne", &"anchor_w", &"anchor_c",
	&"anchor_e", &"anchor_sw", &"anchor_s", &"anchor_se"]
## Wide enough for the largest side (Document.MAX_SIDE) and the arrows.
const SIZE_FIELD_WIDTH: float = 150.0

var _width: SpinBox = SpinBox.new()
var _height: SpinBox = SpinBox.new()
var _anchors: Array[Button] = []
var _anchor_group: ButtonGroup = ButtonGroup.new()


func _init() -> void:
	title = "Resize Canvas"
	ok_button_text = "Resize"
	var column: VBoxContainer = VBoxContainer.new()
	var form: GridContainer = GridContainer.new()
	form.columns = 3
	add_size_row(form, "Width", _width)
	add_size_row(form, "Height", _height)
	column.add_child(form)
	var anchor_label: Label = Label.new()
	anchor_label.text = "Anchor"
	column.add_child(anchor_label)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	for at: int in 9:
		var button: Button = Button.new()
		button.icon = AppTheme.icon(ANCHOR_ICONS[at])
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.toggle_mode = true
		button.button_group = _anchor_group
		button.custom_minimum_size = Vector2(20, 20)
		_anchors.append(button)
		grid.add_child(button)
	column.add_child(grid)
	add_child(column)
	set_anchor(Vector2i.ZERO)
	confirmed.connect(func() -> void: resize_requested.emit(get_size_choice(), get_anchor()))


## Adds "Label [spin box] px" to a 3-column grid, the spin box set up for a canvas
## side. Shared with ScaleImageDialog. The "px" label is named `text` + "Unit".
static func add_size_row(form: GridContainer, text: String, spin: SpinBox) -> void:
	var label: Label = Label.new()
	label.text = text
	form.add_child(label)
	spin.name = text
	spin.min_value = Document.MIN_SIDE
	spin.max_value = Document.MAX_SIDE
	spin.rounded = true
	spin.select_all_on_focus = true
	spin.custom_minimum_size.x = SIZE_FIELD_WIDTH
	form.add_child(spin)
	var unit: Label = Label.new()
	unit.name = text + "Unit"
	unit.text = "px"
	form.add_child(unit)


## Starts from the document's current size, anchored in the middle.
func prepare(current: Vector2i) -> void:
	set_size_choice(current)
	set_anchor(Vector2i.ZERO)


func set_size_choice(choice: Vector2i) -> void:
	_width.value = choice.x
	_height.value = choice.y


func get_size_choice() -> Vector2i:
	return Vector2i(roundi(_width.value), roundi(_height.value))


## Each axis -1, 0 or 1.
func set_anchor(anchor: Vector2i) -> void:
	var cell: Vector2i = anchor.clamp(-Vector2i.ONE, Vector2i.ONE) + Vector2i.ONE
	_anchors[cell.y * 3 + cell.x].button_pressed = true


func get_anchor() -> Vector2i:
	for at: int in 9:
		if _anchors[at].button_pressed:
			return Vector2i(at % 3 - 1, floori(at / 3.0) - 1)
	return Vector2i.ZERO
