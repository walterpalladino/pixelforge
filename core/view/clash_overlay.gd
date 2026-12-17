class_name ClashOverlay
extends Control
## The clash overlay (M7-02): a red outline around each place in the picture that
## breaks the document's retro target, such as a cell with too many colours. It
## only draws rectangles in document pixels; editor's ClashTracker finds them.
##
## Like the GridOverlay it covers exactly the document's rectangle on screen. Each
## outline is red and white dashes, 2 screen pixels wide, so it shows on any colour
## (red art included).

const RED: Color = Color(1.0, 0.1, 0.1)
const LIGHT: Color = Color.WHITE
const WIDTH: float = 2.0
const DASH: float = 4.0

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()

var _rects: Array[Rect2i] = []


func _init() -> void:
	name = "ClashOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


## Outlines these places (document pixels); none for an empty list.
func show_rects(rects: Array[Rect2i]) -> void:
	_rects = rects.duplicate()
	queue_redraw()


func get_rects() -> Array[Rect2i]:
	return _rects.duplicate()


func _draw() -> void:
	var per_pixel: Vector2 = size / Vector2(document_size)
	for rect: Rect2i in _rects:
		var start: Vector2 = (Vector2(rect.position) * per_pixel).floor()
		var end: Vector2 = (Vector2(rect.end) * per_pixel).floor()
		# Inside the place, so neighbouring places do not draw over each other.
		var outline: Rect2 = Rect2(start, end - start).grow(-WIDTH / 2.0)
		draw_rect(outline, LIGHT, false, WIDTH)
		var corners: PackedVector2Array = PackedVector2Array([outline.position,
			Vector2(outline.end.x, outline.position.y), outline.end, Vector2(outline.position.x, outline.end.y)])
		for side: int in 4:
			draw_dashed_line(corners[side], corners[(side + 1) % 4], RED, WIDTH, DASH)
