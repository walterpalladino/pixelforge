class_name FloatingSelection
extends RefCounted
## Selected pixels lifted off a layer (or pasted onto it) that move over it until
## they are committed (one undo step) or cancelled (everything as before).
##
## The floating pixels are drawn into the layer's own picture, over what lies
## underneath, so the canvas shows them with the layer's palette and cycling and
## needs no view of its own. A copy of the picture from before the float began
## gives the undo step its "before" bytes and lets cancel() put everything back.
##
## Only the float's opaque selected pixels are drawn: its transparent pixels show
## what lies underneath. Pixels moved off the canvas are cut off when committed.

var layer: Layer:
	get:
		return _layer
## The float's top-left corner on the canvas; it may lie outside.
var position: Vector2i:
	get:
		return _position
## RG8, the float's size.
var pixels: Image:
	get:
		return _pixels
## Which of the float's pixels belong to it, the float's size.
var mask: SelectionMask:
	get:
		return _mask
## The selection from before the float began (null for none), for undo and cancel.
var selection_before: SelectionMask = null
## What the undo step is called.
var label: String = ""
## Whether the float's mask becomes the selection once committed; otherwise the
## selection goes back to selection_before.
var select_after: bool = true

var _layer: Layer
var _position: Vector2i
var _pixels: Image
var _mask: SelectionMask
## The layer's picture before the float began.
var _snapshot: Image
## The layer's picture under the float.
var _base: Image
## LA8, the float's size: alpha 255 where the float paints (selected and opaque).
var _stencil: Image
## Where the float was last drawn, on the canvas.
var _shown: Rect2i = Rect2i()
## Everything changed since the float began.
var _dirty: Rect2i = Rect2i()


func _init(painted: Layer, float_pixels: Image, float_mask: SelectionMask, at: Vector2i, what: String) -> void:
	_layer = painted
	_pixels = float_pixels
	_mask = float_mask
	_position = at
	label = what
	_snapshot = painted.get_image().duplicate() as Image
	_base = _snapshot.duplicate() as Image
	_stencil = _make_stencil(true)


## Lifts the pixels `selection` covers off `painted`, leaving them transparent
## underneath, and shows them floating where they were. `selection` must not be empty.
static func lift(painted: Layer, selection: SelectionMask, what: String) -> FloatingSelection:
	var bounds: Rect2i = selection.bounds()
	var made: FloatingSelection = FloatingSelection.new(painted, painted.get_image().get_region(bounds),
		selection.region(bounds), bounds.position, what)
	made.selection_before = selection
	made._base.blit_rect_mask(IndexImage.create(bounds.size), made._make_stencil(false),
		Rect2i(Vector2i.ZERO, bounds.size), bounds.position)
	made._touch(bounds)
	made._draw()
	return made


## Floats copies of `float_pixels` (RG8) and `float_mask` (same size) over
## `painted`, with the top-left corner at `at`.
static func paste(painted: Layer, float_pixels: Image, float_mask: SelectionMask, at: Vector2i,
		what: String) -> FloatingSelection:
	var made: FloatingSelection = FloatingSelection.new(painted, float_pixels.duplicate() as Image,
		float_mask.clone(), at, what)
	made._draw()
	return made


func get_size() -> Vector2i:
	return _pixels.get_size()


## The float's rectangle on the canvas (it may reach outside).
func get_rect() -> Rect2i:
	return Rect2i(_position, get_size())


func move_to(at: Vector2i) -> void:
	if at != _position:
		_position = at
		_draw()


## Mirrors the float left to right (horizontal) or top to bottom, in place.
func flip(horizontal: bool) -> void:
	if horizontal:
		_pixels.flip_x()
	else:
		_pixels.flip_y()
	_mask = _mask.flipped(horizontal)
	_stencil = _make_stencil(true)
	_draw()


## Turns the float a quarter around its middle.
func rotate(clockwise: bool) -> void:
	var before: Vector2i = get_size()
	_pixels.rotate_90(CLOCKWISE if clockwise else COUNTERCLOCKWISE)
	_mask = _mask.rotated(clockwise)
	_stencil = _make_stencil(true)
	@warning_ignore("integer_division")
	_position += (before - get_size()) / 2
	_draw()


## Takes the float's pixels away, leaving what lies underneath, as for cut and
## delete. The float shows nothing afterwards; commit() then records the change.
func clear_pixels() -> void:
	_stencil = Image.create_empty(get_size().x, get_size().y, false, Image.FORMAT_LA8)
	_draw()


## The float's mask on a canvas of `canvas_size`, cut off at the edges: the
## selection once committed.
func placed_mask(canvas_size: Vector2i) -> SelectionMask:
	return _mask.placed(canvas_size, _position)


## The undo step for the change on the layer (it is already made), or null if
## the layer ends as it began.
func commit() -> PixelCommand:
	if not _dirty.has_area():
		return null
	return PixelCommand.since(_layer, _snapshot, _dirty, label)


## Puts the layer back as it was before the float began.
func cancel() -> void:
	if _dirty.has_area():
		IndexImage.write_rect(_layer.get_image(), IndexImage.read_rect(_snapshot, _dirty), _dirty.position)
		_layer.mark_changed(_dirty)
	_shown = Rect2i()


## Redraws the float at its position over the picture underneath.
func _draw() -> void:
	var picture: Image = _layer.get_image()
	var now: Rect2i = get_rect().intersection(Rect2i(Vector2i.ZERO, _layer.get_size()))
	var changed: Rect2i = _shown
	if _shown.has_area():
		picture.blit_rect(_base, _shown, _shown.position)
	if now.has_area():
		picture.blit_rect_mask(_pixels, _stencil, Rect2i(Vector2i.ZERO, get_size()), _position)
		changed = now if not changed.has_area() else changed.merge(now)
		_touch(now)
	_shown = now
	if changed.has_area():
		_layer.mark_changed(changed)


func _touch(rect: Rect2i) -> void:
	_dirty = rect if not _dirty.has_area() else _dirty.merge(rect)


## LA8, the float's size: alpha 255 where the mask selects (and, with
## `opaque_only`, the float's pixel is opaque).
func _make_stencil(opaque_only: bool) -> Image:
	var size: Vector2i = get_size()
	var source: PackedByteArray = _pixels.get_data()
	var bits: PackedByteArray = _mask.get_bits()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size.x * size.y * 2)
	for at: int in bits.size():
		if bits[at] != 0 and (not opaque_only or source[at * 2 + 1] != IndexImage.TRANSPARENT):
			bytes[at * 2 + 1] = 255
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_LA8, bytes)
