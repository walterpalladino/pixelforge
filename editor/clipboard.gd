class_name Clipboard
extends RefCounted
## What was last cut or copied: the selected pixels as palette indices and
## coverage (RG8), the mask of which pixels belong to it, and where it came from.
## It belongs to the session, so it outlives the document and can be pasted into
## another one.

## RG8, the size of the copied rectangle; null when empty.
var pixels: Image:
	get:
		return _pixels
## Which pixels of `pixels` were selected.
var mask: SelectionMask:
	get:
		return _mask
## The copied rectangle's top-left corner on its canvas.
var origin: Vector2i:
	get:
		return _origin

var _pixels: Image = null
var _mask: SelectionMask = null
var _origin: Vector2i = Vector2i.ZERO


## Keeps copies of a rectangle's pixels and mask (same size), taken from `at`.
func hold(copied: Image, copied_mask: SelectionMask, at: Vector2i) -> void:
	_pixels = copied.duplicate() as Image
	_mask = copied_mask.clone()
	_origin = at


func is_empty() -> bool:
	return _pixels == null


func clear() -> void:
	_pixels = null
	_mask = null
	_origin = Vector2i.ZERO


## The pixels in colour, for other programs: each selected opaque pixel takes its
## entry of `colors` (missing entries are black), everything else is transparent.
## Null when empty.
func to_rgba(colors: PackedColorArray) -> Image:
	if _pixels == null:
		return null
	var size: Vector2i = _pixels.get_size()
	var source: PackedByteArray = _pixels.get_data()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size.x * size.y * 4)
	for y: int in size.y:
		for x: int in size.x:
			var at: int = y * size.x + x
			if source[at * 2 + 1] == IndexImage.TRANSPARENT or not _mask.is_selected(x, y):
				continue
			var index: int = source[at * 2]
			var color: Color = colors[index] if index < colors.size() else Color.BLACK
			bytes[at * 4] = color.r8
			bytes[at * 4 + 1] = color.g8
			bytes[at * 4 + 2] = color.b8
			bytes[at * 4 + 3] = 255
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, bytes)
