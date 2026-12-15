class_name BrushCursor
extends Control
## The outline of the brush around the document pixel under the pointer, so its
## size and shape show before painting. Drawn dark with a light core, to show on
## any colour.
##
## Like the GridOverlay, it covers exactly the document's rectangle on screen.

const OUTER_COLOR: Color = Color(0.0, 0.0, 0.0, 0.8)
const INNER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()
## The pixel the brush is drawn at.
var pixel: Vector2i = Vector2i.ZERO:
	set(value):
		if value != pixel:
			pixel = value
			queue_redraw()
var shown: bool = false:
	set(value):
		if value != shown:
			shown = value
			queue_redraw()

## Edge segments around the drawn point, in pixels (see Brush.outline()).
var _outline: PackedVector2Array = Brush.outline(Brush.Shape.SQUARE, 1)


func _init() -> void:
	name = "BrushCursor"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_brush(brush_size: int, shape: Brush.Shape) -> void:
	set_outline(Brush.outline(shape, brush_size))


## Any outline: edge segment pairs around the drawn point (a custom brush's).
func set_outline(segments: PackedVector2Array) -> void:
	_outline = segments
	queue_redraw()


## The outline's segments in this control's coordinates.
func segments() -> PackedVector2Array:
	var scale: Vector2 = size / Vector2(document_size)
	var placed: PackedVector2Array = PackedVector2Array()
	placed.resize(_outline.size())
	for at: int in _outline.size():
		placed[at] = ((Vector2(pixel) + _outline[at]) * scale).round()
	return placed


func _draw() -> void:
	if not shown or _outline.is_empty():
		return
	var placed: PackedVector2Array = segments()
	draw_multiline(placed, OUTER_COLOR, 3.0)
	draw_multiline(placed, INNER_COLOR, 1.0)
