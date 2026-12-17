class_name StrokeTool
extends Tool
## A tool that paints on the active layer: one PixelStroke per press, one undo step
## per stroke. Only selected pixels change while there is a selection. Subclasses paint in _begin(), _move() and _end_stroke().
##
## Pixels are in document coordinates and may lie outside the canvas; in tile mode
## the stroke wraps them around.

var _session: EditorSession = null
var _stroke: PixelStroke = null
var _button: Tool.Ink = Tool.Ink.PRIMARY
## Where the stroke began and the latest pointer pixel.
var _start: Vector2i = Vector2i.ZERO
var _last: Vector2i = Vector2i.ZERO


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	var layer: Layer = session.get_active_layer()
	if layer == null or not layer.is_paintable():
		return
	_session = session
	_stroke = PixelStroke.new(layer, session.tile_mode)
	_stroke.mask = session.selection.mask
	_stroke.guard = session.strict_guard(layer)
	if uses_symmetry():
		_stroke.symmetry = session.symmetry
	_button = button
	_start = pixel
	_last = pixel
	_begin(pixel)
	_stroke.end_segment()


func drag(pixel: Vector2i) -> void:
	if _stroke == null or pixel == _last:
		return
	_move(pixel)
	_last = pixel
	_stroke.end_segment()


func release(pixel: Vector2i) -> void:
	if _stroke == null:
		return
	drag(pixel)
	_end_stroke()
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


func uses_symmetry() -> bool:
	return true


## The index this stroke's button paints with.
func _ink() -> int:
	return Tool.index_for(_session.document, _button)


func _other_ink() -> int:
	return Tool.other_index_for(_session.document, _button)


## Paints `settings`' brush along `points` (each touching the one before), the first
## point having moved from `previous` (or a whole stamp when `full_first`). Only the
## pixels each move newly covers are painted, so every pixel is painted once.
## `erase` clears coverage instead of painting.
func _stamp_along(settings: BrushSettings, points: Array[Vector2i], previous: Vector2i, full_first: bool,
		random: RandomNumberGenerator, erase: bool = false) -> void:
	var before: Vector2i = previous
	for at: int in points.size():
		var point: Vector2i = points[at]
		var step: Vector2i = Vector2i.ZERO if at == 0 and full_first else point - before
		if step != Vector2i.ZERO or (at == 0 and full_first):
			_stamp(settings, point, step, random, erase)
		before = point


## One stamp of the brush at `point`; `step` is its move from the last stamp, or
## zero for the whole brush.
func _stamp(settings: BrushSettings, point: Vector2i, step: Vector2i, random: RandomNumberGenerator,
		erase: bool) -> void:
	var ink: int = _ink()
	var other: int = _other_ink()
	var density: float = settings.density_fraction()
	if settings.uses_custom() and not erase:
		_stamp_custom(settings, point, random)
		return
	for offset: Vector2i in Brush.leading(settings.shape, settings.size, step):
		var pixel: Vector2i = point + offset
		if erase:
			_stroke.paint(pixel, 0, IndexImage.TRANSPARENT)
		elif settings.style == Dither.Style.SPRAY:
			if random.randf() < density:
				_stroke.paint(pixel, ink)
		elif Dither.is_primary(settings.style, pixel.x, pixel.y, density):
			_stroke.paint(pixel, ink)
		else:
			_stroke.paint(pixel, other)


## One whole custom stamp at `point`. Each stamp is painted in full: its pixels
## differ, so the newest one lies on top. Own colours keep the stamp's indices
## (spray thins them out); the button's index paints its shape with the style.
func _stamp_custom(settings: BrushSettings, point: Vector2i, random: RandomNumberGenerator) -> void:
	var stamp: BrushStamp = settings.custom
	var offsets: Array[Vector2i] = stamp.offsets()
	var indices: PackedByteArray = stamp.indices()
	var own: bool = settings.colors == BrushSettings.Colors.OWN
	var ink: int = _ink()
	var other: int = _other_ink()
	var density: float = settings.density_fraction()
	for at: int in offsets.size():
		var pixel: Vector2i = point + offsets[at]
		if settings.style == Dither.Style.SPRAY:
			if random.randf() < density:
				_stroke.paint(pixel, indices[at] if own else ink)
		elif own:
			_stroke.paint(pixel, indices[at])
		elif Dither.is_primary(settings.style, pixel.x, pixel.y, density):
			_stroke.paint(pixel, ink)
		else:
			_stroke.paint(pixel, other)


func _begin(_pixel: Vector2i) -> void:
	pass


func _move(_pixel: Vector2i) -> void:
	pass


## Called before the stroke turns into an undo step.
func _end_stroke() -> void:
	pass


func _end() -> void:
	_stroke = null
	_session = null
