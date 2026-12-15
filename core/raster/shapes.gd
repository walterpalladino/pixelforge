class_name Shapes
extends RefCounted
## Rectangles and ellipses for the Box and Ellipse tools. Each shape comes back as
## runs: rectangles of pixels (rows for curves), so big shapes stay cheap. Corners
## are inclusive: a rect from (0, 0) to (3, 3) is 4×4.


## The rectangle a drag from `from` to `to` describes, both corners included.
## `square` makes both sides the longer one; `from_centre` grows it around `from`.
static func drag_rect(from: Vector2i, to: Vector2i, square: bool, from_centre: bool) -> Rect2i:
	var delta: Vector2i = to - from
	if square:
		var side: int = maxi(absi(delta.x), absi(delta.y))
		delta = Vector2i(side if delta.x >= 0 else -side, side if delta.y >= 0 else -side)
	if from_centre:
		var reach: Vector2i = delta.abs()
		return Rect2i(from - reach, reach * 2 + Vector2i.ONE)
	var corner: Vector2i = from + delta
	return Rect2i(from.min(corner), (corner - from).abs() + Vector2i.ONE)


# Rectangles ---------------------------------------------------------------------

## The border of a rectangle, `width` pixels thick, as up to four runs.
static func rectangle_outline(rect: Rect2i, width: int) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	if not rect.has_area():
		return runs
	var thick: int = maxi(1, width)
	if thick * 2 >= rect.size.x or thick * 2 >= rect.size.y:
		runs.append(rect)
		return runs
	runs.append(Rect2i(rect.position, Vector2i(rect.size.x, thick)))
	runs.append(Rect2i(rect.position.x, rect.end.y - thick, rect.size.x, thick))
	var middle: int = rect.size.y - thick * 2
	runs.append(Rect2i(rect.position.x, rect.position.y + thick, thick, middle))
	runs.append(Rect2i(rect.end.x - thick, rect.position.y + thick, thick, middle))
	return runs


## The 1-pixel border of a rectangle as points, clockwise from the top-left
## corner, each pixel once: the path a custom brush is stamped along.
static func rectangle_path(rect: Rect2i) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	if not rect.has_area():
		return points
	var last: Vector2i = rect.end - Vector2i.ONE
	for x: int in range(rect.position.x, last.x + 1):
		points.append(Vector2i(x, rect.position.y))
	for y: int in range(rect.position.y + 1, last.y + 1):
		points.append(Vector2i(last.x, y))
	if last.y > rect.position.y:
		for x: int in range(last.x - 1, rect.position.x - 1, -1):
			points.append(Vector2i(x, last.y))
	if last.x > rect.position.x:
		for y: int in range(last.y - 1, rect.position.y, -1):
			points.append(Vector2i(rect.position.x, y))
	return points


## What lies inside a border of `width`: empty when the border fills the rectangle.
static func rectangle_inside(rect: Rect2i, width: int) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	var inner: Rect2i = rect.grow(-maxi(1, width))
	if inner.has_area():
		runs.append(inner)
	return runs


# Ellipses -----------------------------------------------------------------------

## The 1-pixel outline of the ellipse that fits `rect`, by Alois Zingl's integer
## algorithm ("A Rasterizing Algorithm for Drawing Curves"), which handles even
## widths and heights exactly. Points may repeat where the quadrants meet.
static func ellipse_points(rect: Rect2i) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	if not rect.has_area():
		return points
	var x0: int = rect.position.x
	var y0: int = rect.position.y
	var x1: int = rect.end.x - 1
	var y1: int = rect.end.y - 1
	var a: int = x1 - x0
	var b: int = y1 - y0
	var b1: int = b & 1
	var dx: int = 4 * (1 - a) * b * b
	var dy: int = 4 * (b1 + 1) * a * a
	var err: int = dx + dy + b1 * a * a
	y0 += (b + 1) >> 1
	y1 = y0 - b1
	a *= 8 * a
	b1 = 8 * b * b
	while true:
		points.append(Vector2i(x1, y0))
		points.append(Vector2i(x0, y0))
		points.append(Vector2i(x0, y1))
		points.append(Vector2i(x1, y1))
		var e2: int = 2 * err
		if e2 <= dy:
			y0 += 1
			y1 -= 1
			dy += a
			err += dy
		if e2 >= dx or 2 * err > dy:
			x0 += 1
			x1 -= 1
			dx += b1
			err += dx
		if x0 > x1:
			break
	# Flat ellipses (width 1 or 2) stop too early: finish their tips.
	while y0 - y1 <= b:
		points.append(Vector2i(x0 - 1, y0))
		points.append(Vector2i(x1 + 1, y0))
		points.append(Vector2i(x0 - 1, y1))
		points.append(Vector2i(x1 + 1, y1))
		y0 += 1
		y1 -= 1
	return points


## The whole ellipse that fits `rect`, as one run per row.
static func ellipse_filled(rect: Rect2i) -> Array[Rect2i]:
	return _rows_of(ellipse_points(rect))


## The border of the ellipse that fits `rect`, `width` pixels thick, as row runs.
## Width 1 is exactly the Zingl outline; thicker borders are the ellipse minus the
## ellipse inset by `width`.
static func ellipse_outline(rect: Rect2i, width: int) -> Array[Rect2i]:
	var thick: int = maxi(1, width)
	if thick == 1:
		var runs: Array[Rect2i] = []
		for point: Vector2i in _unique(ellipse_points(rect)):
			runs.append(Rect2i(point, Vector2i.ONE))
		return runs
	var inner: Rect2i = rect.grow(-thick)
	if not inner.has_area():
		return ellipse_filled(rect)
	var hole: Dictionary[int, Vector2i] = _spans_of(ellipse_points(inner))
	var result: Array[Rect2i] = []
	for run: Rect2i in ellipse_filled(rect):
		var y: int = run.position.y
		if not hole.has(y):
			result.append(run)
			continue
		var gap: Vector2i = hole[y]
		if gap.x > run.position.x:
			result.append(Rect2i(run.position.x, y, gap.x - run.position.x, 1))
		if gap.y + 1 < run.end.x:
			result.append(Rect2i(gap.y + 1, y, run.end.x - gap.y - 1, 1))
	return result


## What lies inside a border of `width`, as row runs: together with
## ellipse_outline() it covers ellipse_filled() exactly once.
static func ellipse_inside(rect: Rect2i, width: int) -> Array[Rect2i]:
	var thick: int = maxi(1, width)
	var runs: Array[Rect2i] = []
	if thick > 1:
		var inner: Rect2i = rect.grow(-thick)
		return ellipse_filled(inner) if inner.has_area() else runs
	# Between the left and right outline points of each row.
	var outline: Dictionary[Vector2i, bool] = {}
	for point: Vector2i in ellipse_points(rect):
		outline[point] = true
	for row: Rect2i in ellipse_filled(rect):
		var y: int = row.position.y
		var left: int = row.position.x
		while left < row.end.x and outline.has(Vector2i(left, y)):
			left += 1
		var right: int = row.end.x - 1
		while right >= left and outline.has(Vector2i(right, y)):
			right -= 1
		if right >= left:
			runs.append(Rect2i(left, y, right - left + 1, 1))
	return runs


## The smallest and largest x of the points on each row.
static func _spans_of(points: Array[Vector2i]) -> Dictionary[int, Vector2i]:
	var spans: Dictionary[int, Vector2i] = {}
	for point: Vector2i in points:
		if spans.has(point.y):
			var span: Vector2i = spans[point.y]
			spans[point.y] = Vector2i(mini(span.x, point.x), maxi(span.y, point.x))
		else:
			spans[point.y] = Vector2i(point.x, point.x)
	return spans


static func _rows_of(points: Array[Vector2i]) -> Array[Rect2i]:
	var spans: Dictionary[int, Vector2i] = _spans_of(points)
	var rows: Array[int] = spans.keys()
	rows.sort()
	var runs: Array[Rect2i] = []
	for y: int in rows:
		var span: Vector2i = spans[y]
		runs.append(Rect2i(span.x, y, span.y - span.x + 1, 1))
	return runs


static func _unique(points: Array[Vector2i]) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {}
	var result: Array[Vector2i] = []
	for point: Vector2i in points:
		if not seen.has(point):
			seen[point] = true
			result.append(point)
	return result
