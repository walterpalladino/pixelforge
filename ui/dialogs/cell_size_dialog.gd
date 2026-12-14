class_name CellSizeDialog
extends ConfirmationDialog
## Asks for a custom cell grid size.

signal size_chosen(size: Vector2i)

var _width: SpinBox = SpinBox.new()
var _height: SpinBox = SpinBox.new()


func _init() -> void:
	title = "Cell Grid Size"
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	for row: Array in [["Width", _width], ["Height", _height]]:
		var label: Label = Label.new()
		label.text = row[0]
		form.add_child(label)
		var spin: SpinBox = row[1]
		spin.min_value = 1
		spin.max_value = GridOverlay.MAX_CELL_SIDE
		spin.rounded = true
		spin.suffix = "px"
		form.add_child(spin)
	add_child(form)
	set_size_choice(GridOverlay.DEFAULT_CELL_SIZE)
	confirmed.connect(func() -> void: size_chosen.emit(get_size_choice()))


func set_size_choice(choice: Vector2i) -> void:
	_width.value = choice.x
	_height.value = choice.y


func get_size_choice() -> Vector2i:
	return Vector2i(roundi(_width.value), roundi(_height.value))
