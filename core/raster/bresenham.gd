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


## Clean pixel ratios for Shift-constrained lines: across, down, 1:1, 1:2 and 1:3.
const SNAP_STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
	Vector2i(1, 2), Vector2i(3, 1), Vector2i(1, 3)]


## Moves `to` onto the nearest line from `from` with a clean pixel ratio (see
## SNAP_STEPS), a whole number of steps long, so every stair step is the same.
static func snapped(from: Vector2i, to: Vector2i) -> Vector2i:
	var delta: Vector2i = to - from
	if delta == Vector2i.ZERO:
		return to
	var wanted: Vector2 = Vector2(delta.abs())
	var best: Vector2i = SNAP_STEPS[0]
	var best_angle: float = INF
	for step: Vector2i in SNAP_STEPS:
		var angle: float = absf(Vector2(step).angle_to(wanted))
		if angle < best_angle:
			best_angle = angle
			best = step
	# The number of steps whose end lies closest to the pointer.
	var count: int = maxi(1, roundi(wanted.dot(Vector2(best)) / Vector2(best).length_squared()))
	return from + Vector2i(best.x * signi(delta.x), best.y * signi(delta.y)) * count
