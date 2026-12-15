class_name BrushStamp
extends RefCounted
## A custom brush: a rectangle of palette indices and coverage (RG8, as layers
## store them), captured from a selection. Its transparent pixels stay part of
## the stamp as holes: they paint nothing. Stamps are values: each transform
## returns a new stamp.
##
## The drawn point is the middle pixel; for even sizes, the pixel just below and
## right of the middle, as for the built-in brushes.

## No side grows past this when doubling.
const MAX_SIDE: int = 1024

var size: Vector2i:
	get:
		return _size

var _size: Vector2i
## Index and coverage per pixel, row by row.
var _data: PackedByteArray
## The opaque pixels as offsets from the drawn point, and their indices.
var _offsets: Array[Vector2i] = []
var _indices: PackedByteArray = PackedByteArray()


## From an RG8 picture; null when it has no opaque pixel.
static func from_image(picture: Image) -> BrushStamp:
	if picture == null or picture.is_empty() or picture.get_format() != Image.FORMAT_RG8:
		return null
	var stamp: BrushStamp = BrushStamp.new()
	stamp._set_data(picture.get_size(), picture.get_data())
	return stamp if not stamp._offsets.is_empty() else null


## The selected pixels of an RG8 picture (mask of the same size); unselected
## pixels become holes. Null when no selected pixel is opaque.
static func from_selection(picture: Image, mask: SelectionMask) -> BrushStamp:
	if picture == null or mask == null or picture.get_size() != mask.size:
		return null
	var data: PackedByteArray = picture.get_data()
	var bits: PackedByteArray = mask.get_bits()
	for at: int in bits.size():
		if bits[at] == 0:
			data[at * 2] = 0
			data[at * 2 + 1] = 0
	return from_image(Image.create_from_data(mask.size.x, mask.size.y, false, Image.FORMAT_RG8, data))


## The stamp as an RG8 picture.
func to_image() -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_RG8, _data)


## The top-left pixel's offset from the drawn point.
func origin() -> Vector2i:
	return -Vector2i(_size.x >> 1, _size.y >> 1)


## The opaque pixels as offsets from the drawn point, row by row.
func offsets() -> Array[Vector2i]:
	return _offsets.duplicate()


## The palette index of each pixel offsets() gives, in the same order.
func indices() -> PackedByteArray:
	return _indices.duplicate()


func opaque_count() -> int:
	return _offsets.size()


func flipped(horizontal: bool) -> BrushStamp:
	var picture: Image = to_image()
	if horizontal:
		picture.flip_x()
	else:
		picture.flip_y()
	return from_image(picture)


func rotated(clockwise: bool) -> BrushStamp:
	var picture: Image = to_image()
	picture.rotate_90(CLOCKWISE if clockwise else COUNTERCLOCKWISE)
	return from_image(picture)


## Twice as wide and high, each pixel a 2×2 block; this stamp when that would
## pass MAX_SIDE.
func doubled() -> BrushStamp:
	if _size.x * 2 > MAX_SIDE or _size.y * 2 > MAX_SIDE:
		return self
	var bigger: Vector2i = _size * 2
	var data: PackedByteArray = PackedByteArray()
	data.resize(bigger.x * bigger.y * 2)
	for y: int in bigger.y:
		for x: int in bigger.x:
			var from: int = ((y >> 1) * _size.x + (x >> 1)) * 2
			var to: int = (y * bigger.x + x) * 2
			data[to] = _data[from]
			data[to + 1] = _data[from + 1]
	var stamp: BrushStamp = BrushStamp.new()
	stamp._set_data(bigger, data)
	return stamp


## Half as wide and high (rounded up); each 2×2 block takes its first opaque
## pixel, so one-pixel lines survive. This stamp when it is 1 pixel already.
func halved() -> BrushStamp:
	if _size == Vector2i.ONE:
		return self
	var smaller: Vector2i = Vector2i((_size.x + 1) >> 1, (_size.y + 1) >> 1)
	var data: PackedByteArray = PackedByteArray()
	data.resize(smaller.x * smaller.y * 2)
	for y: int in smaller.y:
		for x: int in smaller.x:
			var to: int = (y * smaller.x + x) * 2
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var source: Vector2i = Vector2i(x * 2, y * 2) + corner
				if source.x >= _size.x or source.y >= _size.y:
					continue
				var from: int = (source.y * _size.x + source.x) * 2
				if _data[from + 1] != 0:
					data[to] = _data[from]
					data[to + 1] = 255
					break
	var stamp: BrushStamp = BrushStamp.new()
	stamp._set_data(smaller, data)
	return stamp


## The edges around the opaque pixels, as pairs of segment end points in pixel
## units around the drawn point (as Brush.outline()).
func outline() -> PackedVector2Array:
	var covered: Dictionary[Vector2i, bool] = {}
	for offset: Vector2i in _offsets:
		covered[offset] = true
	var segments: PackedVector2Array = PackedVector2Array()
	for pixel: Vector2i in _offsets:
		var corner: Vector2 = Vector2(pixel)
		if not covered.has(pixel + Vector2i.UP):
			segments.append_array([corner, corner + Vector2.RIGHT])
		if not covered.has(pixel + Vector2i.DOWN):
			segments.append_array([corner + Vector2.DOWN, corner + Vector2.ONE])
		if not covered.has(pixel + Vector2i.LEFT):
			segments.append_array([corner, corner + Vector2.DOWN])
		if not covered.has(pixel + Vector2i.RIGHT):
			segments.append_array([corner + Vector2.RIGHT, corner + Vector2.ONE])
	return segments


func _set_data(stamp_size: Vector2i, data: PackedByteArray) -> void:
	_size = stamp_size
	_data = data
	_offsets.clear()
	_indices = PackedByteArray()
	var top_left: Vector2i = origin()
	for y: int in _size.y:
		for x: int in _size.x:
			var at: int = (y * _size.x + x) * 2
			if _data[at + 1] != 0:
				_offsets.append(top_left + Vector2i(x, y))
				_indices.append(_data[at])
