class_name PixelStroke
extends RefCounted
## Paints on one layer during a stroke and turns the result into one undo step.
##
## Pixels go to the layer at once, so the stroke shows while drawing. Views are told
## once per segment (end_segment()), not once per pixel. A copy of the layer's
## picture taken at the start gives the undo step its "before" bytes.

var layer: Layer:
	get:
		return _layer

var _layer: Layer
## Pixels outside the canvas come in at the opposite edge (tile mode).
var _wrap: bool
var _snapshot: Image
var _dirty: Rect2i = Rect2i()
var _segment: Rect2i = Rect2i()


func _init(painted: Layer, wrap: bool = false) -> void:
	_layer = painted
	_wrap = wrap
	_snapshot = painted.get_image().duplicate() as Image


## Writes one pixel through the layer, so locks and alpha lock apply.
func plot(pixel: Vector2i, index: int, coverage: int = IndexImage.OPAQUE) -> void:
	var at: Vector2i = pixel
	if _wrap:
		var size: Vector2i = _layer.get_size()
		at = Vector2i(posmod(pixel.x, size.x), posmod(pixel.y, size.y))
	if _layer.set_pixel(at.x, at.y, index, coverage):
		var touched: Rect2i = Rect2i(at, Vector2i.ONE)
		_dirty = touched if not _dirty.has_area() else _dirty.merge(touched)
		_segment = touched if not _segment.has_area() else _segment.merge(touched)


## Tells views about the pixels painted since the last segment.
func end_segment() -> void:
	if _segment.has_area():
		_layer.mark_changed(_segment)
		_segment = Rect2i()


## Ends the stroke: the undo step for it, or null if no pixel changed.
func finish(what: String) -> PixelCommand:
	end_segment()
	if not _dirty.has_area():
		return null
	return PixelCommand.since(_layer, _snapshot, _dirty, what)


## Puts back the pixels as they were before the stroke.
func cancel() -> void:
	end_segment()
	if _dirty.has_area():
		IndexImage.write_rect(_layer.get_image(), IndexImage.read_rect(_snapshot, _dirty), _dirty.position)
		_layer.mark_changed(_dirty)
		_dirty = Rect2i()
