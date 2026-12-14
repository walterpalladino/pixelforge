class_name Bresenham
extends RefCounted
## Integer lines. Used between stroke samples so fast strokes have no gaps.


## Every pixel on the line from `from` to `to`, both included, in order. Each pixel
## touches the previous one by a side or a corner, and there is one pixel per step
## along the longer axis, so the line is never thicker than one pixel.
static func line(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var dx: int = absi(to.x - from.x)
	var dy: int = -absi(to.y - from.y)
	var sx: int = 1 if from.x < to.x else -1
	var sy: int = 1 if from.y < to.y else -1
	var error: int = dx + dy
	var at: Vector2i = from
	while true:
		points.append(at)
		if at == to:
			break
		var doubled: int = 2 * error
		if doubled >= dy:
			error += dy
			at.x += sx
		if doubled <= dx:
			error += dx
			at.y += sy
	return points
