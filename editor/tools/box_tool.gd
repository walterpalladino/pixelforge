class_name BoxTool
extends ShapeTool
## Rectangles, dragged corner to corner. The line width is the brush size; with a
## custom brush the outline is the brush stamped along the rectangle's edge. Shift
## makes a square; Alt (pressed during the drag) grows it from the press point.

enum Fill { OUTLINE, FILLED, FILLED_OUTLINED }

const FILL_NAMES: PackedStringArray = ["Outline", "Filled", "Filled + outline"]

## FILLED_OUTLINED fills with the button's index and outlines with the other one.
var fill: Fill = Fill.OUTLINE


func _init(settings: BrushSettings) -> void:
	super(settings)
	id = &"box"
	label = "Box"
	key = KEY_R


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
	if _stamps_outline() and fill != Fill.FILLED:
		if fill == Fill.FILLED_OUTLINED:
			_paint_runs(Shapes.rectangle_inside(rect, 1), _ink())
		_stamp_points(Shapes.rectangle_path(rect))
		return
	match fill:
		Fill.OUTLINE:
			_paint_runs(Shapes.rectangle_outline(rect, brush.size), _ink())
		Fill.FILLED:
			_stroke.paint_run(rect, _ink())
		Fill.FILLED_OUTLINED:
			_paint_runs(Shapes.rectangle_inside(rect, brush.size), _ink())
			_paint_runs(Shapes.rectangle_outline(rect, brush.size), _other_ink())
