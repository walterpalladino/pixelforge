class_name CanvasOps
extends RefCounted
## Whole-picture operations on RG8 layer pictures: resize the canvas around an
## anchor, scale, flip and rotate by 90°. Each returns a new picture and leaves the
## original alone.


## The picture on a canvas of `size`. `anchor` says which part stays put: each axis
## is -1 (left or top), 0 (centre) or 1 (right or bottom). New areas are
## transparent; what falls outside is cut off.
static func resized(picture: Image, size: Vector2i, anchor: Vector2i) -> Image:
	var result: Image = IndexImage.create(size)
	var at: Vector2i = placement(picture.get_size(), size, anchor)
	# The part of the old picture that lands inside the new canvas.
	var source: Rect2i = Rect2i(-at, size).intersection(Rect2i(Vector2i.ZERO, picture.get_size()))
	if source.has_area():
		result.blit_rect(picture, source, source.position + at)
	return result


## The picture stretched or shrunk to `size`. Each new pixel copies the old one
## nearest (index and coverage): palette indices cannot be blended. Whole-number
## scales (2×, or half) keep every pixel the same size.
static func scaled(picture: Image, size: Vector2i) -> Image:
	var result: Image = picture.duplicate() as Image
	if size != picture.get_size():
		result.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	return result


## Where the old picture's top-left corner lands on the new canvas.
static func placement(old_size: Vector2i, new_size: Vector2i, anchor: Vector2i) -> Vector2i:
	var room: Vector2i = new_size - old_size
	var factor: Vector2i = anchor.clamp(-Vector2i.ONE, Vector2i.ONE) + Vector2i.ONE
	# 0, half or all of the extra room. A centred odd difference rounds toward zero,
	# so growing and then shrinking by the same amount gives back the same picture.
	return Vector2i(int(room.x * factor.x / 2.0), int(room.y * factor.y / 2.0))


static func flipped(picture: Image, horizontal: bool) -> Image:
	var result: Image = picture.duplicate() as Image
	if horizontal:
		result.flip_x()
	else:
		result.flip_y()
	return result


static func rotated(picture: Image, clockwise: bool) -> Image:
	var result: Image = picture.duplicate() as Image
	result.rotate_90(CLOCKWISE if clockwise else COUNTERCLOCKWISE)
	return result
