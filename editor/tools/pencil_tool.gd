class_name PencilTool
extends Tool
## Freehand drawing, 1 pixel wide for now (sizes, shapes and dithers come in M1).
## Samples are joined with Bresenham lines, so fast strokes have no gaps. One
## stroke is one undo step.

var _session: EditorSession = null
var _stroke: PixelStroke = null
var _index: int = 0
var _last: Vector2i = Vector2i.ZERO


func _init() -> void:
	id = &"pencil"
	label = "Pencil"
	key = KEY_B


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	var layer: Layer = session.get_active_layer()
	if layer == null or not layer.is_paintable():
		return
	_session = session
	_stroke = PixelStroke.new(layer, session.tile_mode)
	_index = Tool.index_for(session.document, button)
	_last = pixel
	_stroke.plot(pixel, _index)
	_stroke.end_segment()


func drag(pixel: Vector2i) -> void:
	if _stroke == null or pixel == _last:
		return
	var points: Array[Vector2i] = Bresenham.line(_last, pixel)
	# The first point was drawn by the previous sample.
	for at: int in range(1, points.size()):
		_stroke.plot(points[at], _index)
	_stroke.end_segment()
	_last = pixel


func release(pixel: Vector2i) -> void:
	if _stroke == null:
		return
	drag(pixel)
	var command: PixelCommand = _stroke.finish(label)
	if command != null:
		_session.undo_stack.record(command)
	_end()


func cancel() -> void:
	if _stroke != null:
		_stroke.cancel()
	_end()


func is_busy() -> bool:
	return _stroke != null


func _end() -> void:
	_stroke = null
	_session = null
