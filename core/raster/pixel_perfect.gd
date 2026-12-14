class_name PixelPerfect
extends RefCounted
## Removes the L-shaped corners of 1-pixel strokes: where a stroke steps sideways
## and then down (or the like), the corner pixel goes, leaving a clean diagonal.
##
## Works while drawing: push() each new pixel of the stroke and plot what it
## returns. Each pixel is held back until the next one shows whether it is a
## corner; finish() returns the last one.

var _last: Vector2i = Vector2i.ZERO
var _has_last: bool = false
var _pending: Vector2i = Vector2i.ZERO
var _has_pending: bool = false


## The pixels that are now certain, in order (none, one or, rarely, none for a corner).
func push(pixel: Vector2i) -> Array[Vector2i]:
	var ready: Array[Vector2i] = []
	if _has_pending and pixel == _pending:
		return ready
	if not _has_pending:
		_pending = pixel
		_has_pending = true
		return ready
	if _has_last and is_corner(_last, _pending, pixel):
		# Drop the corner: the next pixel is checked against the same last one.
		_pending = pixel
		return ready
	ready.append(_pending)
	_last = _pending
	_has_last = true
	_pending = pixel
	return ready


## The pixel still held back, if any.
func finish() -> Array[Vector2i]:
	var ready: Array[Vector2i] = []
	if _has_pending:
		ready.append(_pending)
	_has_pending = false
	_has_last = false
	return ready


## Whether `middle` is the corner of an L between `before` and `after`.
static func is_corner(before: Vector2i, middle: Vector2i, after: Vector2i) -> bool:
	var first: Vector2i = (middle - before).abs()
	var second: Vector2i = (after - middle).abs()
	var straight_steps: bool = first.x + first.y == 1 and second.x + second.y == 1
	return straight_steps and (after - before).abs() == Vector2i.ONE


## The whole stroke at once.
static func filter(points: Array[Vector2i]) -> Array[Vector2i]:
	var perfect: PixelPerfect = PixelPerfect.new()
	var result: Array[Vector2i] = []
	for point: Vector2i in points:
		result.append_array(perfect.push(point))
	result.append_array(perfect.finish())
	return result
