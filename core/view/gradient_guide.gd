class_name GradientGuide
extends Control
## The line of a range gradient fill while it is dragged: from the start point
## (a filled marker) to the end point (a hollow marker). A radial gradient also
## shows its circle, which reaches the last index. Hidden when there is no guide.
##
## Like the GridOverlay, it covers exactly the document's rectangle on screen;
## points are in document coordinates. With aspect correction the circle is drawn
## as the ellipse it really is on screen.

const LINE_COLOR: Color = Color.WHITE
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.8)
const MARKER_RADIUS: float = 4.0
const CIRCLE_SEGMENTS: int = 64

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()
## Start and end in document coordinates, or empty for no guide.
var points: PackedVector2Array = PackedVector2Array():
	set(value):
		points = value
		visible = points.size() == 2
		queue_redraw()
var radial: bool = false:
	set(value):
		radial = value
		queue_redraw()


func _init() -> void:
	name = "GradientGuide"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	resized.connect(queue_redraw)


## A point in document coordinates, in this control's coordinates.
func to_screen(point: Vector2) -> Vector2:
	return point * size / Vector2(document_size)


## The circle's outline on screen (empty unless radial).
func circle_on_screen() -> PackedVector2Array:
	var outline: PackedVector2Array = PackedVector2Array()
	if not radial or points.size() != 2:
		return outline
	var radius: float = points[0].distance_to(points[1])
	for at: int in CIRCLE_SEGMENTS + 1:
		var angle: float = TAU * at / CIRCLE_SEGMENTS
		outline.append(to_screen(points[0] + Vector2.from_angle(angle) * radius))
	return outline


func _draw() -> void:
	if points.size() != 2:
		return
	var start: Vector2 = to_screen(points[0])
	var end: Vector2 = to_screen(points[1])
	var circle: PackedVector2Array = circle_on_screen()
	if not circle.is_empty():
		draw_polyline(circle, SHADOW_COLOR, 3.0)
		draw_polyline(circle, LINE_COLOR, 1.0)
	draw_line(start, end, SHADOW_COLOR, 3.0)
	draw_line(start, end, LINE_COLOR, 1.0)
	draw_circle(start, MARKER_RADIUS + 1.0, SHADOW_COLOR)
	draw_circle(start, MARKER_RADIUS, LINE_COLOR)
	draw_circle(end, MARKER_RADIUS + 1.0, SHADOW_COLOR, false, 3.0)
	draw_circle(end, MARKER_RADIUS, LINE_COLOR, false, 1.0)
