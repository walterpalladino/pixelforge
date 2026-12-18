class_name PicturePrep
extends RefCounted
## Getting a full-colour picture ready for a few colours and dithering: the
## steps artists take by hand before quantizing, applied before the colours are
## chosen and the pixels mapped (PictureImport with dithering, TargetConvert).
## 1. Size first (downscaled()): shrink by averaging (trilinear, through
##    box-filtered mipmaps), so each new pixel is the average look of the ones it
##    replaces, not one of them picked at random; dithering then works on the
##    size it will be seen at. (Godot's Lanczos does not widen its filter when
##    shrinking: halving a one-pixel checker with it keeps one of its colours.)
## 2. Hard edges (hard_edges()): anti-aliased edges have see-through pixels
##    whose colours are blends of the shape and whatever was behind it. Each
##    pixel becomes fully opaque (alpha at least half) or fully clear, and an
##    edge pixel that stays takes the colour of its most solid neighbour, so the
##    in-between shades do not take palette entries or dither into fringes.
## 3. Separation (boosted()): contrast up about a fifth and saturation up a
##    little, so quantizing keeps edges readable instead of muddying mid-tones.
## Blurry areas inside the picture are left as they are: dithering is what draws
## their gradients.

## How much contrast and saturation rise (0.2 is 20 % more).
const CONTRAST: float = 0.2
const SATURATION: float = 0.1
## Alpha from which a pixel is opaque (as ColorMapper).
const OPAQUE_FROM: int = 128
## Alpha from which a pixel's colour is the shape's own, not a blend.
const SOLID_FROM: int = 250


## All three steps: `picture` (any format) at `size` (its own when zero),
## RGBA8.
static func prepared(picture: Image, size: Vector2i = Vector2i.ZERO) -> Image:
	var result: Image = downscaled(picture, size if size != Vector2i.ZERO else picture.get_size())
	result = hard_edges(result)
	return boosted(result)


## `picture` at `size`, RGBA8: shrunk by averaging (trilinear), enlarged by copying
## the nearest pixel (enlarging adds no detail to smooth), the same size as it
## is.
static func downscaled(picture: Image, size: Vector2i) -> Image:
	var result: Image = picture.duplicate() as Image
	result.convert(Image.FORMAT_RGBA8)
	size = size.max(Vector2i.ONE)
	if size == result.get_size():
		return result
	var shrinking: bool = size.x <= result.get_width() and size.y <= result.get_height()
	result.resize(size.x, size.y, Image.INTERPOLATE_TRILINEAR if shrinking else Image.INTERPOLATE_NEAREST)
	return result


## Every pixel fully opaque or fully clear; edge pixels kept take the colour of
## their most opaque neighbour (8 around) when it is more solid than they are.
## RGBA8.
static func hard_edges(picture: Image) -> Image:
	var result: Image = picture.duplicate() as Image
	result.convert(Image.FORMAT_RGBA8)
	var width: int = result.get_width()
	var height: int = result.get_height()
	var data: PackedByteArray = result.get_data()
	var out: PackedByteArray = data.duplicate()
	for y: int in height:
		for x: int in width:
			var at: int = (y * width + x) * 4
			var alpha: int = data[at + 3]
			if alpha >= SOLID_FROM:
				out[at + 3] = 255
				continue
			if alpha < OPAQUE_FROM:
				out[at] = 0
				out[at + 1] = 0
				out[at + 2] = 0
				out[at + 3] = 0
				continue
			var best: int = at
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var nx: int = x + dx
					var ny: int = y + dy
					if nx < 0 or ny < 0 or nx >= width or ny >= height:
						continue
					var near: int = (ny * width + nx) * 4
					if data[near + 3] > data[best + 3]:
						best = near
			out[at] = data[best]
			out[at + 1] = data[best + 1]
			out[at + 2] = data[best + 2]
			out[at + 3] = 255
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, out)


## Contrast (around mid-grey) and saturation raised by `contrast` and
## `saturation` (0.2 = 20 %). Alpha is kept. RGBA8.
static func boosted(picture: Image, contrast: float = CONTRAST, saturation: float = SATURATION) -> Image:
	var result: Image = picture.duplicate() as Image
	result.convert(Image.FORMAT_RGBA8)
	result.adjust_bcs(1.0, 1.0 + contrast, 1.0 + saturation)
	return result
