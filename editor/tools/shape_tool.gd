class_name ShapeTool
extends StrokeTool
## A tool that drags out a shape from the press point: Line, Box and Ellipse. The
## shape is painted on the layer while dragging, as a live preview, and repainted
## from the untouched picture whenever the pointer or a modifier key changes.

var brush: BrushSettings = null
## Spray and other random parts repeat exactly on every repaint of one stroke.
var _seed: int = 0


func _init(settings: BrushSettings) -> void:
	brush = settings


func cursor_size() -> int:
	return brush.size


func _begin(pixel: Vector2i) -> void:
	_seed = randi()
	_redraw(pixel)


func _move(pixel: Vector2i) -> void:
	_redraw(pixel)


func _modifiers_changed() -> void:
	if _stroke != null:
		_redraw(_last)
		_stroke.end_segment()


func _redraw(pixel: Vector2i) -> void:
	_stroke.restore()
	_draw_shape(_start, pixel)


## Paints the shape from `from` to `to` (the press and pointer pixels).
func _draw_shape(_from: Vector2i, _to: Vector2i) -> void:
	pass


func cursor_outline() -> PackedVector2Array:
	return brush.custom.outline() if brush.uses_custom() else super()


## Whether outlines are drawn by stamping the custom brush along them.
func _stamps_outline() -> bool:
	return brush.uses_custom()


## Stamps the custom brush at every point, in order.
func _stamp_points(points: Array[Vector2i]) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = _seed
	for point: Vector2i in points:
		_stamp(brush, point, Vector2i.ZERO, random, false)


## Paints runs of one index.
func _paint_runs(runs: Array[Rect2i], index: int) -> void:
	for run: Rect2i in runs:
		_stroke.paint_run(run, index)
