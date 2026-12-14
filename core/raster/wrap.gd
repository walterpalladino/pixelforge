class_name Wrap
extends RefCounted
## Coordinates for tile mode: whatever leaves the canvas on one side comes back on
## the other.


## The pixel inside the canvas that `pixel` lands on.
static func point(pixel: Vector2i, canvas: Vector2i) -> Vector2i:
	return Vector2i(posmod(pixel.x, canvas.x), posmod(pixel.y, canvas.y))


## A rectangle split into the pieces that land inside the canvas: one to four
## pieces, or the whole canvas when the rectangle is at least as large.
static func rect(area: Rect2i, canvas: Vector2i) -> Array[Rect2i]:
	var pieces: Array[Rect2i] = []
	if not area.has_area():
		return pieces
	var xs: Array[Vector2i] = _spans(area.position.x, area.size.x, canvas.x)
	var ys: Array[Vector2i] = _spans(area.position.y, area.size.y, canvas.y)
	for y: Vector2i in ys:
		for x: Vector2i in xs:
			pieces.append(Rect2i(x.x, y.x, x.y, y.y))
	return pieces


## Start and length of the pieces of a span along one axis.
static func _spans(start: int, length: int, side: int) -> Array[Vector2i]:
	var spans: Array[Vector2i] = []
	if length >= side:
		spans.append(Vector2i(0, side))
		return spans
	var first: int = posmod(start, side)
	var first_length: int = mini(length, side - first)
	spans.append(Vector2i(first, first_length))
	if first_length < length:
		spans.append(Vector2i(0, length - first_length))
	return spans
