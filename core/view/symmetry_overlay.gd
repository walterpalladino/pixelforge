class_name SymmetryOverlay
extends Control
## The symmetry axes over the canvas, each with a handle just outside the document
## for dragging it: above the top edge for the vertical line (horizontal mirroring),
## left of the left edge for the horizontal line (vertical mirroring).
##
## Like the GridOverlay, it covers exactly the document's rectangle on screen.

enum Handle { NONE, X_AXIS, Y_AXIS }

const LINE_COLOR: Color = Color(1.0, 0.35, 0.7, 0.85)
## Handle size and distance from the document edge, in screen pixels.
const HANDLE_SIZE: float = 9.0
const HANDLE_GAP: float = 4.0

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()
var mode: Symmetry.Mode = Symmetry.Mode.NONE:
	set(value):
		mode = value
		queue_redraw()
var axis: Vector2 = Vector2.ZERO:
	set(value):
		axis = value
		queue_redraw()


func _init() -> void:
	name = "SymmetryOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func mirrors_x() -> bool:
	return mode == Symmetry.Mode.HORIZONTAL or mode == Symmetry.Mode.BOTH


func mirrors_y() -> bool:
	return mode == Symmetry.Mode.VERTICAL or mode == Symmetry.Mode.BOTH


## Where the axis lies in this control's coordinates.
func axis_on_screen() -> Vector2:
	return axis * size / Vector2(document_size)


## The middle of a handle in this control's coordinates.
func handle_centre(handle: Handle) -> Vector2:
	var at: Vector2 = axis_on_screen()
	var reach: float = HANDLE_GAP + HANDLE_SIZE / 2.0
	return Vector2(at.x, -reach) if handle == Handle.X_AXIS else Vector2(-reach, at.y)


## The handle under a point in this control's coordinates, if any.
func handle_at(point: Vector2) -> Handle:
	for handle: Handle in [Handle.X_AXIS, Handle.Y_AXIS]:
		var used: bool = mirrors_x() if handle == Handle.X_AXIS else mirrors_y()
		if used and point.distance_to(handle_centre(handle)) <= HANDLE_SIZE:
			return handle
	return Handle.NONE


## The axis after dragging `handle` to a point in this control's coordinates.
func dragged_axis(handle: Handle, point: Vector2) -> Vector2:
	var document_point: Vector2 = point * Vector2(document_size) / size
	if handle == Handle.X_AXIS:
		return Vector2(document_point.x, axis.y)
	return Vector2(axis.x, document_point.y)


func _draw() -> void:
	var at: Vector2 = axis_on_screen().round()
	var half: float = HANDLE_SIZE / 2.0
	if mirrors_x():
		draw_line(Vector2(at.x, 0.0), Vector2(at.x, size.y), LINE_COLOR, 1.0)
		var tip: Vector2 = Vector2(at.x, -HANDLE_GAP)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-half, -HANDLE_SIZE),
			tip + Vector2(half, -HANDLE_SIZE)]), LINE_COLOR)
	if mirrors_y():
		draw_line(Vector2(0.0, at.y), Vector2(size.x, at.y), LINE_COLOR, 1.0)
		var tip: Vector2 = Vector2(-HANDLE_GAP, at.y)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-HANDLE_SIZE, -half),
			tip + Vector2(-HANDLE_SIZE, half)]), LINE_COLOR)
