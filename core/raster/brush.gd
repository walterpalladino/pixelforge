class_name Brush
extends RefCounted
## Brush shapes as 1-bit stamps: the pixels a brush covers around the point it is
## drawn at. Stamps are made once per shape and size and then reused.
##
## The drawn point is the stamp's middle pixel; for even sizes, the pixel just
## below and right of the middle. Shapes are tuned for pixel art: round 3 is a
## plus, round 4 a 4×4 square with its corners cut.

enum Shape { SQUARE, ROUND, DIAMOND }

const MIN_SIZE: int = 1
const MAX_SIZE: int = 32

static var _cache: Dictionary[int, Array] = {}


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
