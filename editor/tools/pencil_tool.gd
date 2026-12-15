class_name PencilTool
extends StrokeTool
## Freehand drawing with the shared brush: size, shape, solid, ordered dither or
## spray. Samples are joined with Bresenham lines, so fast strokes have no gaps.
## Pixel-perfect drops the L-shaped corners of 1-pixel strokes. One stroke is one
## undo step.

const SHAPE_NAMES: PackedStringArray = ["Square", "Round", "Diamond", "Custom"]
## For brushes that cannot be custom (the Eraser's).
const BUILTIN_SHAPE_NAMES: PackedStringArray = ["Square", "Round", "Diamond"]
const SHAPE_ICONS: PackedStringArray = ["shape_square", "shape_round", "shape_diamond", "shape_custom"]
const STYLE_NAMES: PackedStringArray = ["Solid", "Checker", "Bayer 2×2", "Bayer 4×4", "Spray"]

var brush: BrushSettings = null

var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _perfect: PixelPerfect = null


func _init(settings: BrushSettings) -> void:
	id = &"pencil"
	label = "Pencil"
	key = KEY_B
	brush = settings


func get_options() -> Array[ToolOption]:
	var options: Array[ToolOption] = [
		ToolOption.number("Size", brush, &"size", Brush.MIN_SIZE, Brush.MAX_SIZE, "px"),
		ToolOption.choice("Shape", brush, &"shape", SHAPE_NAMES, SHAPE_ICONS),
		ToolOption.choice("Style", brush, &"style", STYLE_NAMES),
		ToolOption.number("Density", brush, &"density", 0, 100, "%"),
		ToolOption.toggle("Pixel-perfect", brush, &"pixel_perfect"),
		ToolOption.choice("Colours", brush, &"colors", BrushSettings.COLOR_NAMES),
	]
	return options


func cursor_size() -> int:
	return brush.size


func cursor_shape() -> Brush.Shape:
	return brush.shape


func cursor_outline() -> PackedVector2Array:
	return brush.outline()


func _begin(pixel: Vector2i) -> void:
	_random.randomize()
	_perfect = PixelPerfect.new() if brush.pixel_perfect and brush.size == 1 and not brush.uses_custom() else null
	_trace([pixel], pixel, true)


func _move(pixel: Vector2i) -> void:
	# The first point was drawn by the previous sample.
	_trace(Bresenham.line(_last, pixel).slice(1), _last, false)


func _end_stroke() -> void:
	if _perfect != null:
		_trace_perfect(_perfect.finish())
		_stroke.end_segment()
		_perfect = null


func _trace(points: Array[Vector2i], previous: Vector2i, full_first: bool) -> void:
	if _perfect != null:
		for point: Vector2i in points:
			_trace_perfect(_perfect.push(point))
	else:
		_stamp_along(brush, points, previous, full_first, _random)


func _trace_perfect(ready: Array[Vector2i]) -> void:
	for point: Vector2i in ready:
		_stamp(brush, point, Vector2i.ZERO, _random, false)
