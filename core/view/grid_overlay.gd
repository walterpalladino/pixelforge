class_name GridOverlay
extends Control
## Lines drawn over the canvas: the pixel grid (only from 4 screen pixels per
## document pixel, where it helps), an optional cell grid for tiles and retro cell
## limits, and in tile mode an outline of the middle tile.
##
## The overlay covers exactly the document's rectangle on screen (the middle tile in
## tile mode); whoever places the canvas places it too.

## Screen pixels per document pixel, on the smaller axis, from which the pixel grid shows.
const MIN_PIXEL_GRID_SCALE: float = 4.0
const DEFAULT_PIXEL_COLOR: Color = Color(0.5, 0.5, 0.5, 0.35)
const DEFAULT_CELL_COLOR: Color = Color(0.25, 0.6, 1.0, 0.75)
const TILE_BORDER_COLOR: Color = Color(1.0, 0.8, 0.2, 0.9)
const DEFAULT_CELL_SIZE: Vector2i = Vector2i(8, 8)
const MAX_CELL_SIDE: int = 256

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()
var pixel_grid: bool = false:
	set(value):
		pixel_grid = value
		queue_redraw()
var pixel_color: Color = DEFAULT_PIXEL_COLOR:
	set(value):
		pixel_color = value
		queue_redraw()
var cell_grid: bool = false:
	set(value):
		cell_grid = value
		queue_redraw()
var cell_size: Vector2i = DEFAULT_CELL_SIZE:
	set(value):
		cell_size = value.clamp(Vector2i.ONE, Vector2i(MAX_CELL_SIDE, MAX_CELL_SIDE))
		queue_redraw()
var cell_color: Color = DEFAULT_CELL_COLOR:
	set(value):
		cell_color = value
		queue_redraw()
var tile_border: bool = false:
	set(value):
		tile_border = value
		queue_redraw()


func _init() -> void:
	name = "GridOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


## Screen pixels per document pixel, on each axis.
func pixel_scale() -> Vector2:
	return size / Vector2(document_size)


## Whether the pixel grid is drawn at the current scale.
func pixel_grid_shown() -> bool:
	var scale: Vector2 = pixel_scale()
	return pixel_grid and minf(scale.x, scale.y) >= MIN_PIXEL_GRID_SCALE


func _draw() -> void:
	if pixel_grid_shown():
		_draw_lines(lines(document_size, size, Vector2i.ONE), pixel_color)
	if cell_grid:
		_draw_lines(lines(document_size, size, cell_size), cell_color)
	if tile_border:
		draw_rect(Rect2(Vector2.ZERO, size), TILE_BORDER_COLOR, false, 1.0)


func _draw_lines(points: PackedVector2Array, color: Color) -> void:
	if not points.is_empty():
		draw_multiline(points, color)


## Segment end points of the grid lines inside a document of `document_size` drawn
## at `drawn_size`: every `step` document pixels, not on the outer edges.
static func lines(grid_document_size: Vector2i, drawn_size: Vector2, step: Vector2i) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	var scale: Vector2 = drawn_size / Vector2(grid_document_size)
	for x: int in range(step.x, grid_document_size.x, step.x):
		var at: float = roundf(x * scale.x)
		points.append(Vector2(at, 0.0))
		points.append(Vector2(at, drawn_size.y))
	for y: int in range(step.y, grid_document_size.y, step.y):
		var at: float = roundf(y * scale.y)
		points.append(Vector2(0.0, at))
		points.append(Vector2(drawn_size.x, at))
	return points
