class_name PaletteGrid
extends Control
## The palette's entries as swatches, 16 to a row. A click selects an entry,
## Shift-click selects a range from the selected entry, and dragging one swatch
## onto another asks to move it there. Unused entries can be marked.

## An entry was clicked; `extend` when Shift was held.
signal entry_clicked(index: int, extend: bool)
## A swatch was dragged from one entry onto another.
signal entry_dragged(from: int, to: int)

const COLUMNS: int = 16
const CELL: float = 18.0
const SELECTED_COLOR: Color = Color.WHITE
const RANGE_COLOR: Color = Color(1.0, 0.8, 0.2)
const UNUSED_COLOR: Color = Color(1.0, 0.25, 0.25)

var palette: Palette = null:
	set(value):
		palette = value
		_update_size()
		queue_redraw()
var selected: int = 0:
	set(value):
		selected = value
		queue_redraw()
## The other end of the selected range, or -1 for none.
var range_end: int = -1:
	set(value):
		range_end = value
		queue_redraw()
## Entries to mark as unused.
var unused: PackedInt32Array = PackedInt32Array():
	set(value):
		unused = value
		queue_redraw()

var _press_index: int = -1


func _init() -> void:
	name = "PaletteGrid"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_size()


## The entry under a point in this control, or -1.
func index_at(point: Vector2) -> int:
	if palette == null or point.x < 0.0 or point.y < 0.0:
		return -1
	var column: int = floori(point.x / CELL)
	var row: int = floori(point.y / CELL)
	if column >= COLUMNS:
		return -1
	var index: int = row * COLUMNS + column
	return index if index < palette.size() else -1


func cell_rect(index: int) -> Rect2:
	return Rect2(Vector2(index % COLUMNS, floori(index / float(COLUMNS))) * CELL, Vector2(CELL, CELL))


## The selected range, low end first; just the selected entry when there is none.
func selected_range() -> Vector2i:
	if range_end < 0:
		return Vector2i(selected, selected)
	return Vector2i(mini(selected, range_end), maxi(selected, range_end))


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var index: int = index_at(click.position)
	if click.pressed:
		_press_index = index
	else:
		if _press_index >= 0 and index >= 0 and index != _press_index:
			entry_dragged.emit(_press_index, index)
		elif index >= 0 and index == _press_index:
			entry_clicked.emit(index, click.shift_pressed)
		_press_index = -1
	accept_event()


func _draw() -> void:
	if palette == null:
		return
	var low_high: Vector2i = selected_range()
	for index: int in palette.size():
		var rect: Rect2 = cell_rect(index)
		draw_rect(rect.grow(-1.0), palette.get_color(index))
		if range_end >= 0 and index >= low_high.x and index <= low_high.y:
			draw_rect(rect.grow(-0.5), RANGE_COLOR, false, 1.0)
	for index: int in unused:
		if index < palette.size():
			var rect: Rect2 = cell_rect(index).grow(-4.0)
			draw_line(rect.position, rect.end, UNUSED_COLOR, 2.0)
	if selected >= 0 and selected < palette.size():
		var rect: Rect2 = cell_rect(selected)
		draw_rect(rect.grow(0.5), Color.BLACK, false, 3.0)
		draw_rect(rect, SELECTED_COLOR, false, 1.0)


func _update_size() -> void:
	var count: int = palette.size() if palette != null else Palette.MAX_SIZE
	var rows: int = ceili(count / float(COLUMNS))
	custom_minimum_size = Vector2(COLUMNS * CELL, maxi(1, rows) * CELL)
