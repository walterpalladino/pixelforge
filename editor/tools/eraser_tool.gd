class_name EraserTool
extends StrokeTool
## Makes pixels transparent with a brush of its own size and shape. "Only the
## button's index" erases just the pixels of the primary index (left button) or the
## secondary index (right button). Alpha-locked layers keep their pixels.

var brush: BrushSettings = BrushSettings.new()
var only_button_index: bool = false

var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	id = &"eraser"
	label = "Eraser"
	key = KEY_E


func get_options() -> Array[ToolOption]:
	var options: Array[ToolOption] = [
		ToolOption.number("Size", brush, &"size", Brush.MIN_SIZE, Brush.MAX_SIZE, "px"),
		ToolOption.choice("Shape", brush, &"shape", PencilTool.BUILTIN_SHAPE_NAMES, PencilTool.SHAPE_ICONS.slice(0, 3)),
		ToolOption.toggle("Only the button's index", self, &"only_button_index"),
	]
	return options


func cursor_size() -> int:
	return brush.size


func cursor_shape() -> Brush.Shape:
	return brush.shape


func _begin(pixel: Vector2i) -> void:
	_stroke.only_index = _ink() if only_button_index else -1
	_stamp_along(brush, [pixel], pixel, true, _random, true)


func _move(pixel: Vector2i) -> void:
	_stamp_along(brush, Bresenham.line(_last, pixel).slice(1), _last, false, _random, true)
