class_name SelectionOverlay
extends Control
## Marching ants: the outline of a selection, drawn along the edges between
## selected and unselected pixels as black and white dashes that crawl along.
##
## Like the GridOverlay it covers exactly the document's rectangle on screen. The
## mask may be smaller than the document and placed anywhere (a floating
## selection): moving it only moves the outline, which is worked out again only
## when the mask itself changes.

const DASH: float = 4.0
## Seconds per one-pixel step of the march.
const STEP_TIME: float = 0.08
const LIGHT: Color = Color.WHITE
const DARK: Color = Color.BLACK

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()

var _mask: SelectionMask = null
var _at: Vector2i = Vector2i.ZERO
## Edges in the mask's own pixels, as start and end point pairs, merged into runs.
var _edges: PackedVector2Array = PackedVector2Array()
var _phase: int = 0
var _clock: float = 0.0


func _init() -> void:
	name = "SelectionOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	resized.connect(queue_redraw)


## Shows `mask` with its top-left corner at `at` (document pixels), or nothing
## for null.
func show_mask(mask: SelectionMask, at: Vector2i = Vector2i.ZERO) -> void:
	if mask != _mask:
		_mask = mask
		_edges = edges_of(mask) if mask != null else PackedVector2Array()
	_at = at
	visible = mask != null
	set_process(visible)
	queue_redraw()


## The edges being shown, in document coordinates: start and end point pairs.
func get_edges() -> PackedVector2Array:
	var placed: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in _edges:
		placed.append(point + Vector2(_at))
	return placed


## The edges between selected and unselected pixels (the mask's border counts as
## unselected), as start and end point pairs in the mask's pixels. Neighbouring
## edges along a row or column are merged into one.
static func edges_of(mask: SelectionMask) -> PackedVector2Array:
	var edges: PackedVector2Array = PackedVector2Array()
	var bounds: Rect2i = mask.bounds()
	if not bounds.has_area():
		return edges
	# Horizontal edges lie on the line above row y, from x to the run's end.
	for y: int in range(bounds.position.y, bounds.end.y + 1):
		var start: int = -1
		for x: int in range(bounds.position.x, bounds.end.x + 1):
			var edge: bool = x < bounds.end.x and mask.is_selected(x, y) != mask.is_selected(x, y - 1)
			if edge and start < 0:
				start = x
			elif not edge and start >= 0:
				edges.append(Vector2(start, y))
				edges.append(Vector2(x, y))
				start = -1
	for x: int in range(bounds.position.x, bounds.end.x + 1):
		var start: int = -1
		for y: int in range(bounds.position.y, bounds.end.y + 1):
			var edge: bool = y < bounds.end.y and mask.is_selected(x, y) != mask.is_selected(x - 1, y)
			if edge and start < 0:
				start = y
			elif not edge and start >= 0:
				edges.append(Vector2(x, start))
				edges.append(Vector2(x, y))
				start = -1
	return edges


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= STEP_TIME:
		_clock = fmod(_clock, STEP_TIME)
		_phase = (_phase + 1) % int(DASH * 2.0)
		queue_redraw()


func _draw() -> void:
	if _edges.is_empty():
		return
	var per_pixel: Vector2 = size / Vector2(document_size)
	var light: PackedVector2Array = PackedVector2Array()
	var dark: PackedVector2Array = PackedVector2Array()
	for at: int in range(0, _edges.size(), 2):
		# Half a screen pixel in, so 1-px lines land on whole pixels.
		var from: Vector2 = ((_edges[at] + Vector2(_at)) * per_pixel).floor() + Vector2(0.5, 0.5)
		var to: Vector2 = ((_edges[at + 1] + Vector2(_at)) * per_pixel).floor() + Vector2(0.5, 0.5)
		light.append(from)
		light.append(to)
		_add_dashes(dark, from, to)
	draw_multiline(light, LIGHT, 1.0)
	if not dark.is_empty():
		draw_multiline(dark, DARK, 1.0)


## The dark dashes of a horizontal or vertical line. Dashes are placed by screen
## position (x + y), so they line up across edges and all march the same way.
func _add_dashes(dashes: PackedVector2Array, from: Vector2, to: Vector2) -> void:
	var direction: Vector2 = (to - from).normalized()
	var length: float = from.distance_to(to)
	var period: float = DASH * 2.0
	var origin: float = from.x + from.y + _phase
	# Distance along the line to the start of the first dark dash at or before it.
	var start: float = -fposmod(origin, period)
	while start < length:
		var dash_from: float = maxf(start, 0.0)
		var dash_to: float = minf(start + DASH, length)
		if dash_to > dash_from:
			dashes.append(from + direction * dash_from)
			dashes.append(from + direction * dash_to)
		start += period
