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


## Paints runs of one index.
func _paint_runs(runs: Array[Rect2i], index: int) -> void:
	for run: Rect2i in runs:
		_stroke.paint_run(run, index)
