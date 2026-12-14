class_name SwatchStrip
extends Control
## A row of colour swatches, for previews.

const CELL: Vector2 = Vector2(18.0, 18.0)

var colors: PackedColorArray = PackedColorArray():
	set(value):
		colors = value
		custom_minimum_size = Vector2(CELL.x * maxi(1, colors.size()), CELL.y)
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = CELL


func _draw() -> void:
	for at: int in colors.size():
		draw_rect(Rect2(Vector2(at * CELL.x, 0.0), CELL).grow(-1.0), colors[at])
