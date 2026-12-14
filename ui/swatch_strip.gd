class_name SwatchStrip
extends Control
## Colour swatches in a row, or in rows of `columns`, for previews.

const CELL: Vector2 = Vector2(18.0, 18.0)

var colors: PackedColorArray = PackedColorArray():
	set(value):
		colors = value
		_fit()
## Swatches per row; 0 puts them all in one row.
var columns: int = 0:
	set(value):
		columns = maxi(0, value)
		_fit()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = CELL


func _draw() -> void:
	for at: int in colors.size():
		var cell: Vector2i = Vector2i(at, 0) if columns == 0 else Vector2i(at % columns, floori(float(at) / columns))
		draw_rect(Rect2(Vector2(cell) * CELL, CELL).grow(-1.0), colors[at])


func _fit() -> void:
	var count: int = maxi(1, colors.size())
	if columns == 0:
		custom_minimum_size = Vector2(CELL.x * count, CELL.y)
	else:
		custom_minimum_size = Vector2(CELL.x * mini(columns, count), CELL.y * ceili(float(count) / columns))
	queue_redraw()
