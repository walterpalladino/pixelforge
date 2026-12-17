class_name PixelStroke
extends RefCounted
## Paints on one layer during a stroke and turns the result into one undo step.
##
## Pixels go to the layer at once, so the stroke shows while drawing. Views are told
## once per segment (end_segment()), not once per pixel. A copy of the layer's
## picture taken at the start gives the undo step its "before" bytes.
##
## paint() and paint_run() add the symmetry images; plot() writes one pixel only.
## Shape tools redraw their preview with restore() and paint again.

var layer: Layer:
	get:
		return _layer
## Mirrors painted pixels; null or inactive for none.
var symmetry: Symmetry = null
## When 0 or more, only opaque pixels of this index change (the Eraser's "erase
## only primary index").
var only_index: int = -1
## The selection: only pixels it selects change. Null paints anywhere.
var mask: SelectionMask = null
## Strict mode (M7-03): asked before each pixel is written. Null allows all.
var guard: StrictGuard = null

var _layer: Layer
## Pixels outside the canvas come in at the opposite edge (tile mode).
var _wrap: bool
var _snapshot: Image
var _dirty: Rect2i = Rect2i()
var _segment: Rect2i = Rect2i()


func _init(painted: Layer, wrap: bool = false) -> void:
	_layer = painted
	_wrap = wrap
	_snapshot = painted.get_image().duplicate() as Image


## The layer's picture as it was when the stroke began.
func get_snapshot() -> Image:
	return _snapshot


## Writes one pixel through the layer, so locks and alpha lock apply.
func plot(pixel: Vector2i, index: int, coverage: int = IndexImage.OPAQUE) -> void:
	var at: Vector2i = pixel
	if _wrap:
		at = Wrap.point(pixel, _layer.get_size())
	if mask != null and not mask.is_selected(at.x, at.y):
		return
	if only_index >= 0 and (not _layer.has_point(at.x, at.y) or not _layer.is_opaque(at.x, at.y) \
			or _layer.get_index(at.x, at.y) != only_index):
		return
	if guard != null and not guard.allows(at, index, coverage):
		return
	if _layer.set_pixel(at.x, at.y, index, coverage):
		_touch(Rect2i(at, Vector2i.ONE))


## Writes a pixel and its symmetry images.
func paint(pixel: Vector2i, index: int, coverage: int = IndexImage.OPAQUE) -> void:
	if symmetry == null or not symmetry.is_active():
		plot(pixel, index, coverage)
		return
	for image: Vector2i in symmetry.images(pixel):
		plot(image, index, coverage)


## Paints a rectangle of one index, with its symmetry images. Writes whole blocks
## unless alpha lock, only_index or the selection mask needs a check per pixel.
func paint_run(run: Rect2i, index: int, coverage: int = IndexImage.OPAQUE) -> void:
	if not _can_write_blocks():
		for y: int in range(run.position.y, run.end.y):
			for x: int in range(run.position.x, run.end.x):
				paint(Vector2i(x, y), index, coverage)
		return
	var colour: Color = IndexImage.encode(index, coverage)
	for image: Rect2i in _images_of(run):
		for piece: Rect2i in _on_canvas(image):
			_layer.get_image().fill_rect(piece, colour)
			_touch(piece)


## Paints a row of opaque pixels from `start` rightwards, one index each, with
## their symmetry images, a whole row at a time where it can (see paint_run()).
func paint_row(start: Vector2i, indices: PackedByteArray) -> void:
	if not _can_write_blocks():
		for at: int in indices.size():
			paint(start + Vector2i(at, 0), indices[at])
		return
	_write_row(start, indices)
	if symmetry == null or not symmetry.is_active():
		return
	# Images mirrored left to right read the row backwards. A row mirrored onto
	# itself is written twice; the mirrored copy wins, which keeps it symmetric.
	var reversed: PackedByteArray = indices.duplicate()
	reversed.reverse()
	var mirrored: Vector2i = Vector2i(symmetry.mirror_x(start.x + indices.size() - 1), symmetry.mirror_y(start.y))
	var mirrors_x: bool = symmetry.mode == Symmetry.Mode.HORIZONTAL or symmetry.mode == Symmetry.Mode.BOTH
	var mirrors_y: bool = symmetry.mode == Symmetry.Mode.VERTICAL or symmetry.mode == Symmetry.Mode.BOTH
	if mirrors_x:
		_write_row(Vector2i(mirrored.x, start.y), reversed)
	if mirrors_y:
		_write_row(Vector2i(start.x, mirrored.y), indices)
	if mirrors_x and mirrors_y:
		_write_row(mirrored, reversed)


## Ends the stroke: the undo step for it, or null if no pixel changed.
func finish(what: String) -> PixelCommand:
	end_segment()
	if not _dirty.has_area():
		return null
	# Block writes touch pixels that may already have had the colour.
	if IndexImage.same(IndexImage.read_rect(_snapshot, _dirty), IndexImage.read_rect(_layer.get_image(), _dirty)):
		return null
	return PixelCommand.since(_layer, _snapshot, _dirty, what)


## Tells views about the pixels painted since the last segment.
func end_segment() -> void:
	if _segment.has_area():
		_layer.mark_changed(_segment)
		_segment = Rect2i()




## Puts back the pixels as they were before the stroke. The stroke can go on
## painting afterwards, as shape previews do.
func restore() -> void:
	end_segment()
	if _dirty.has_area():
		IndexImage.write_rect(_layer.get_image(), IndexImage.read_rect(_snapshot, _dirty), _dirty.position)
		_layer.mark_changed(_dirty)
		_dirty = Rect2i()
		if guard != null:
			guard.forget()


## Abandons the stroke: puts back the pixels as they were.
func cancel() -> void:
	restore()


func _touch(touched: Rect2i) -> void:
	_dirty = touched if not _dirty.has_area() else _dirty.merge(touched)
	_segment = touched if not _segment.has_area() else _segment.merge(touched)


## Whether pixels can be written in blocks: no alpha lock, index filter, selection
## or strict mode to check pixel by pixel.
func _can_write_blocks() -> bool:
	return only_index < 0 and mask == null and guard == null and not _layer.alpha_lock and _layer.is_paintable()


## A rectangle and its symmetry images, without repeats.
func _images_of(rect: Rect2i) -> Array[Rect2i]:
	var images: Array[Rect2i] = [rect]
	if symmetry == null or not symmetry.is_active():
		return images
	var corner: Vector2i = Vector2i(symmetry.mirror_x(rect.end.x - 1), symmetry.mirror_y(rect.end.y - 1))
	var mirrors_x: bool = symmetry.mode == Symmetry.Mode.HORIZONTAL or symmetry.mode == Symmetry.Mode.BOTH
	var mirrors_y: bool = symmetry.mode == Symmetry.Mode.VERTICAL or symmetry.mode == Symmetry.Mode.BOTH
	var found: Array[Rect2i] = []
	if mirrors_x:
		found.append(Rect2i(Vector2i(corner.x, rect.position.y), rect.size))
	if mirrors_y:
		found.append(Rect2i(Vector2i(rect.position.x, corner.y), rect.size))
	if mirrors_x and mirrors_y:
		found.append(Rect2i(corner, rect.size))
	for image: Rect2i in found:
		if not images.has(image):
			images.append(image)
	return images


## The parts of a rectangle on the canvas: clipped, or wrapped round in tile mode.
func _on_canvas(rect: Rect2i) -> Array[Rect2i]:
	var canvas_size: Vector2i = _layer.get_size()
	if _wrap:
		return Wrap.rect(rect, canvas_size)
	var pieces: Array[Rect2i] = []
	var inside: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, canvas_size))
	if inside.has_area():
		pieces.append(inside)
	return pieces


## Writes a row of opaque pixels without symmetry.
func _write_row(start: Vector2i, indices: PackedByteArray) -> void:
	var run: Rect2i = Rect2i(start, Vector2i(indices.size(), 1))
	var canvas: Rect2i = Rect2i(Vector2i.ZERO, _layer.get_size())
	if _wrap and not canvas.encloses(run):
		for at: int in indices.size():
			plot(start + Vector2i(at, 0), indices[at])
		return
	var inside: Rect2i = run.intersection(canvas)
	if not inside.has_area():
		return
	var skip: int = inside.position.x - start.x
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(inside.size.x * 2)
	for at: int in inside.size.x:
		bytes[at * 2] = indices[skip + at]
		bytes[at * 2 + 1] = IndexImage.OPAQUE
	var row: Image = Image.create_from_data(inside.size.x, 1, false, IndexImage.FORMAT, bytes)
	_layer.get_image().blit_rect(row, Rect2i(Vector2i.ZERO, inside.size), inside.position)
	_touch(inside)
