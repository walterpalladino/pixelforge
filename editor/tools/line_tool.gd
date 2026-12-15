class_name LineTool
extends ShapeTool
## Straight lines with the shared brush (size, shape and style). Shift snaps the
## end to a clean pixel ratio: across, down, 1:1, 1:2 or 1:3.

var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(settings: BrushSettings) -> void:
	super(settings)
	id = &"line"
	label = "Line"
	key = KEY_L


func get_options() -> Array[ToolOption]:
	var options: Array[ToolOption] = [
		ToolOption.number("Size", brush, &"size", Brush.MIN_SIZE, Brush.MAX_SIZE, "px"),
		ToolOption.choice("Shape", brush, &"shape", PencilTool.SHAPE_NAMES, PencilTool.SHAPE_ICONS),
		ToolOption.choice("Style", brush, &"style", PencilTool.STYLE_NAMES),
		ToolOption.number("Density", brush, &"density", 0, 100, "%"),
		ToolOption.choice("Colours", brush, &"colors", BrushSettings.COLOR_NAMES),
	]
	return options


func cursor_shape() -> Brush.Shape:
	return brush.shape


func cursor_outline() -> PackedVector2Array:
	return brush.outline()


## Where the line ends for a pointer at `to`.
func end_for(from: Vector2i, to: Vector2i) -> Vector2i:
	return Bresenham.snapped(from, to) if shift else to


func _draw_shape(from: Vector2i, to: Vector2i) -> void:
	_random.seed = _seed
	_stamp_along(brush, Bresenham.line(from, end_for(from, to)), from, true, _random)
