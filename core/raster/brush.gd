class_name Brush
extends RefCounted
## Brush shapes as 1-bit stamps: the pixels a brush covers around the point it is
## drawn at. Stamps are made once per shape and size and then reused.
##
## The drawn point is the stamp's middle pixel; for even sizes, the pixel just
## below and right of the middle. Shapes are tuned for pixel art: round 3 is a
## plus, round 4 a 4×4 square with its corners cut.

## CUSTOM paints with a captured stamp (BrushStamp), which the brush settings
## hold; here it stands for a square, for whoever asks without the stamp.
enum Shape { SQUARE, ROUND, DIAMOND, CUSTOM }

const MIN_SIZE: int = 1
const MAX_SIZE: int = 32

static var _cache: Dictionary[int, Array] = {}
static var _leading_cache: Dictionary[int, Array] = {}


## The offsets from the drawn point of every pixel the brush covers, row by row.
static func offsets(shape: Shape, size: int) -> Array[Vector2i]:
	var side: int = clampi(size, MIN_SIZE, MAX_SIZE)
	var key: int = shape * 1000 + side
	if not _cache.has(key):
		_cache[key] = _make(shape, side)
	var cached: Array[Vector2i] = []
	cached.assign(_cache[key])
	return cached


## The pixels the brush covers when drawn at `at`.
static func stamp(shape: Shape, size: int, at: Vector2i) -> Array[Vector2i]:
	var pixels: Array[Vector2i] = offsets(shape, size)
	for index: int in pixels.size():
		pixels[index] += at
	return pixels


## The stamp's bounding box around the drawn point, as offsets.
static func bounds(size: int) -> Rect2i:
	var side: int = clampi(size, MIN_SIZE, MAX_SIZE)
	var half: int = side >> 1
	return Rect2i(-half, -half, side, side)


## The offsets a brush newly covers when it moves one pixel by `step` (each axis
## -1, 0 or 1): stamping only these along a line paints the same pixels as full
## stamps, with far fewer writes. A zero or longer step gives the whole stamp.
static func leading(shape: Shape, size: int, step: Vector2i) -> Array[Vector2i]:
	if step == Vector2i.ZERO or absi(step.x) > 1 or absi(step.y) > 1:
		return offsets(shape, size)
	var side: int = clampi(size, MIN_SIZE, MAX_SIZE)
	var key: int = (shape * 1000 + side) * 9 + (step.y + 1) * 3 + step.x + 1
	if not _leading_cache.has(key):
		var whole: Array[Vector2i] = offsets(shape, side)
		var found: Array[Vector2i] = []
		for offset: Vector2i in whole:
			# Covered before the move when offset + step was part of the old stamp.
			if not whole.has(offset + step):
				found.append(offset)
		_leading_cache[key] = found
	var cached: Array[Vector2i] = []
	cached.assign(_leading_cache[key])
	return cached


## The edges around the brush's pixels, as pairs of segment end points in pixel
## units around the drawn point: pixel (x, y) spans (x, y) to (x + 1, y + 1).
static func outline(shape: Shape, size: int) -> PackedVector2Array:
	var pixels: Array[Vector2i] = offsets(shape, size)
	var covered: Dictionary[Vector2i, bool] = {}
	for pixel: Vector2i in pixels:
		covered[pixel] = true
	var segments: PackedVector2Array = PackedVector2Array()
	for pixel: Vector2i in pixels:
		var corner: Vector2 = Vector2(pixel)
		if not covered.has(pixel + Vector2i.UP):
			segments.append_array([corner, corner + Vector2.RIGHT])
		if not covered.has(pixel + Vector2i.DOWN):
			segments.append_array([corner + Vector2.DOWN, corner + Vector2.ONE])
		if not covered.has(pixel + Vector2i.LEFT):
			segments.append_array([corner, corner + Vector2.DOWN])
		if not covered.has(pixel + Vector2i.RIGHT):
			segments.append_array([corner + Vector2.RIGHT, corner + Vector2.ONE])
	return segments


static func _make(shape: Shape, side: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var box: Rect2i = bounds(side)
	var radius: float = side / 2.0
	for y: int in range(box.position.y, box.end.y):
		for x: int in range(box.position.x, box.end.x):
			# Distance from the stamp's centre to this pixel's centre.
			var dx: float = x - box.position.x + 0.5 - radius
			var dy: float = y - box.position.y + 0.5 - radius
			if _covers(shape, dx, dy, radius):
				found.append(Vector2i(x, y))
	return found


static func _covers(shape: Shape, dx: float, dy: float, radius: float) -> bool:
	match shape:
		Shape.ROUND:
			return dx * dx + dy * dy <= radius * radius - radius * 0.5
		Shape.DIAMOND:
			return absf(dx) + absf(dy) <= radius
		_:
			return true
