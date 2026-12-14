class_name CanvasLayout
extends RefCounted
## Where the document sits on screen: integer zoom, pan and pixel aspect, and the
## conversions between screen points and document pixels.
##
## "Screen" means the local coordinates of the control the canvas is drawn in.
## Zoom is a whole factor from 1 to 32. Aspect correction stretches one axis by the
## pixel aspect ratio to show the true pixel shape (wide pixels stretch x, tall
## pixels stretch y), so a stretched axis can have a fractional scale. The canvas is
## always placed on whole screen pixels.

const MIN_ZOOM: int = 1
const MAX_ZOOM: int = 32
## The zoom levels the mouse wheel steps through.
const ZOOM_STEPS: Array[int] = [1, 2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 24, 32]
## How much of the canvas, in screen pixels, always stays inside the area.
const MIN_VISIBLE: float = 32.0

var document_size: Vector2i = Vector2i(320, 200)
## Width over height of one document pixel.
var pixel_aspect: float = 1.0
## Whether pixels are shown with their true shape; when off they are square.
var aspect_correction: bool = true
var zoom: int = 1:
	set(value):
		zoom = clampi(value, MIN_ZOOM, MAX_ZOOM)
## Where the document's top-left corner is on screen, before rounding.
var offset: Vector2 = Vector2.ZERO


## Screen pixels per document pixel, on each axis.
func pixel_size() -> Vector2:
	var scale: Vector2 = Vector2(zoom, zoom)
	if aspect_correction and pixel_aspect > 1.0:
		scale.x *= pixel_aspect
	elif aspect_correction and pixel_aspect < 1.0:
		scale.y /= pixel_aspect
	return scale


## The document's top-left corner on screen, on whole pixels.
func origin() -> Vector2:
	return offset.round()


## Where the whole document is drawn on screen.
func canvas_rect() -> Rect2:
	return Rect2(origin(), Vector2(document_size) * pixel_size())


## The document position under a screen point, in pixels with fractions.
func to_document(screen_point: Vector2) -> Vector2:
	return (screen_point - origin()) / pixel_size()


## The document pixel under a screen point. It may be outside the document.
func to_pixel(screen_point: Vector2) -> Vector2i:
	return Vector2i(to_document(screen_point).floor())


## Where a document position is on screen.
func to_screen(document_point: Vector2) -> Vector2:
	return origin() + document_point * pixel_size()


func contains_pixel(pixel: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, document_size).has_point(pixel)


## Changes the zoom, keeping the document point under `anchor` where it is.
func zoom_at(new_zoom: int, anchor: Vector2) -> void:
	var under: Vector2 = (anchor - offset) / pixel_size()
	zoom = new_zoom
	offset = anchor - under * pixel_size()


## One zoom step in (`steps` > 0) or out (`steps` < 0), around `anchor`.
func zoom_step(steps: int, anchor: Vector2) -> void:
	zoom_at(stepped_zoom(zoom, steps), anchor)


func pan_by(delta: Vector2) -> void:
	offset += delta


## Puts the document in the middle of an area.
func center_in(area_size: Vector2) -> void:
	offset = (area_size - canvas_rect().size) / 2.0


## The largest zoom step at which the whole document fits in an area, at least 1.
func fit_zoom(area_size: Vector2) -> int:
	var best: int = MIN_ZOOM
	var unscaled: Vector2 = Vector2(document_size) * pixel_size() / float(zoom)
	for step: int in ZOOM_STEPS:
		var scaled: Vector2 = unscaled * float(step)
		if scaled.x <= area_size.x and scaled.y <= area_size.y:
			best = step
	return best


## Zooms to fit_zoom() and centres.
func fit_in(area_size: Vector2) -> void:
	zoom = fit_zoom(area_size)
	center_in(area_size)


## Pulls the canvas back so at least MIN_VISIBLE pixels of it stay in the area.
func keep_visible(area_size: Vector2) -> void:
	var canvas: Vector2 = canvas_rect().size
	var keep: Vector2 = Vector2(minf(MIN_VISIBLE, canvas.x), minf(MIN_VISIBLE, canvas.y))
	offset = offset.clamp(keep - canvas, area_size - keep)


## The zoom `steps` steps away along ZOOM_STEPS from any zoom.
static func stepped_zoom(from: int, steps: int) -> int:
	var at: int = 0
	while at < ZOOM_STEPS.size() - 1 and ZOOM_STEPS[at] < from:
		at += 1
	# A zoom between two steps counts as the lower one when stepping in.
	if ZOOM_STEPS[at] > from and steps > 0:
		at -= 1
	return ZOOM_STEPS[clampi(at + steps, 0, ZOOM_STEPS.size() - 1)]
