class_name Composite
extends RefCounted
## Stacking of RG8 layer pictures, for merging layers. Coverage is all or nothing,
## so an opaque pixel above simply replaces what is below.


## `lower` with the opaque pixels of `upper` on top, as a new picture. Both must be
## RG8 and the same size.
static func over(lower: Image, upper: Image) -> Image:
	# The same bytes read as luminance + alpha make coverage the alpha channel, so
	# the engine's masked blit copies exactly the opaque pixels.
	var mask: Image = Image.create_from_data(upper.get_width(), upper.get_height(), false, Image.FORMAT_LA8,
		upper.get_data())
	var result: Image = lower.duplicate() as Image
	result.blit_rect_mask(upper, mask, Rect2i(Vector2i.ZERO, upper.get_size()), Vector2i.ZERO)
	return result


## The pictures stacked bottom first, as a new picture. Needs at least one.
static func flatten(pictures: Array[Image]) -> Image:
	var result: Image = pictures[0].duplicate() as Image
	for at: int in range(1, pictures.size()):
		result = over(result, pictures[at])
	return result
