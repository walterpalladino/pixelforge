class_name EllipseTool
extends ShapeTool
## Ellipses fitted to the dragged rectangle (Zingl's integer algorithm, exact for
## even sizes). The line width is the brush size; with a custom brush the outline
## is the brush stamped along the 1-pixel ellipse. Shift makes a circle; Alt
## (pressed during the drag) grows it from the press point.

enum Fill { OUTLINE, FILLED }

const FILL_NAMES: PackedStringArray = ["Outline", "Filled"]

var fill: Fill = Fill.OUTLINE


func _init(settings: BrushSettings) -> void:
	super(settings)
	id = &"ellipse"
	label = "Ellipse"
	key = KEY_O


func get_options() -> Array[ToolOption]:
	var options: Array[ToolOption] = [
		ToolOption.choice("Fill", self, &"fill", FILL_NAMES),
		ToolOption.number("Line width", brush, &"size", Brush.MIN_SIZE, Brush.MAX_SIZE, "px"),
	]
	return options


func cursor_size() -> int:
	return 1


func _draw_shape(from: Vector2i, to: Vector2i) -> void:
	var rect: Rect2i = Shapes.drag_rect(from, to, shift, alt)
	if fill == Fill.OUTLINE and _stamps_outline():
		_stamp_points(Shapes.ellipse_points(rect))
		return
	if fill == Fill.FILLED:
		_paint_runs(Shapes.ellipse_filled(rect), _ink())
	else:
		_paint_runs(Shapes.ellipse_outline(rect, brush.size), _ink())
