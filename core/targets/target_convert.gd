class_name TargetConvert
extends RefCounted
## Converting a picture to a target (Image > Target, M7-06) goes through full
## colour: the picture as shown becomes 24-bit RGB (shown_rgb()), is fitted to
## the screen's size (fitted()), and the target's mode turns the RGB into its own
## palette indices under its rules (TargetMode.convert()), so each cell can choose
## its colours from what the pixels really look like.
## With dithering, the picture can first be prepared for it (EditorSession.
## convert_to_target()'s `prepare`): shrunk smoothly to the screen, and its
## contrast and saturation raised (PicturePrep).

## How a picture of another size is fitted to the screen.
enum Fit {
	## Proportions kept, as large as fits, centred; the rest is filled.
	SCALE_TO_FIT,
	## Stretched to the screen's size.
	STRETCH,
	## Pixels keep their size; cut or filled around the centre.
	CROP,
}


## The picture as exported, in full colour (RGBA8, opaque): visible pixel layers
## stacked, clear pixels showing the background colour, cycling off.
static func shown_rgb(document: Document) -> Image:
	var picture: Image = TargetCheck.picture_of(document)
	var data: PackedByteArray = picture.get_data()
	var colors: PackedColorArray = document.get_palette().get_colors()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(256 * 3)
	for index: int in mini(256, colors.size()):
		bytes[index * 3] = colors[index].r8
		bytes[index * 3 + 1] = colors[index].g8
		bytes[index * 3 + 2] = colors[index].b8
	var background: int = document.background_index
	var count: int = document.size.x * document.size.y
	var rgb: PackedByteArray = PackedByteArray()
	rgb.resize(count * 4)
	for at: int in count:
		var index: int = data[at * 2] if data[at * 2 + 1] != 0 else background
		rgb[at * 4] = bytes[index * 3]
		rgb[at * 4 + 1] = bytes[index * 3 + 1]
		rgb[at * 4 + 2] = bytes[index * 3 + 2]
		rgb[at * 4 + 3] = 255
	return Image.create_from_data(document.size.x, document.size.y, false, Image.FORMAT_RGBA8, rgb)


## `picture` (any format) fitted to `size` as `fit` says; uncovered areas take
## `fill`. Scaling copies the nearest pixel, as layers are scaled the same way;
## `smooth` (a full-colour picture prepared for dithering) shrinks it with a
## smooth filter instead (PicturePrep.downscaled(), RGBA8).
## Fitting keeps the picture's shape as it is seen: `from_aspect` is the
## picture's pixel aspect (width over height), `to_aspect` the screen's. A photo
## of square pixels fitted to the C64's multicolour screen (pixels 1.87 wide)
## takes about half as many pixels across, so it shows at its own proportions.
## CROP keeps the pixels' seen size, so it rescales across when the aspects
## differ; STRETCH fills the screen whatever the shape.
static func fitted(picture: Image, size: Vector2i, fit: Fit, fill: Color, smooth: bool = false,
		from_aspect: float = 1.0, to_aspect: float = 1.0) -> Image:
	var scaled: Image = picture
	var old_size: Vector2i = picture.get_size()
	# The picture's size in the screen's pixels at its seen size.
	var across: float = old_size.x * from_aspect / to_aspect
	var target: Vector2i = Vector2i(maxi(1, roundi(across)), old_size.y)
	if fit == Fit.STRETCH:
		target = size
	elif fit == Fit.SCALE_TO_FIT:
		var factor: float = minf(float(size.x) / across, float(size.y) / old_size.y)
		target = Vector2i(roundi(across * factor), roundi(old_size.y * factor)).clamp(Vector2i.ONE, size)
	if target != old_size:
		scaled = PicturePrep.downscaled(picture, target) if smooth else CanvasOps.scaled(picture, target)
	var result: Image = Image.create_empty(size.x, size.y, false, picture.get_format())
	result.fill(fill)
	var at: Vector2i = CanvasOps.placement(scaled.get_size(), size, Vector2i.ZERO)
	var source: Rect2i = Rect2i(-at, size).intersection(Rect2i(Vector2i.ZERO, scaled.get_size()))
	if source.has_area():
		result.blit_rect(scaled, source, source.position + at)
	return result


## Each pixel of `rgb` (RGBA8) as the nearest of the first `usable` entries of
## `colors` (OKLab), opaque. RG8.
static func nearest_picture(rgb: Image, colors: PackedColorArray, usable: int) -> Image:
	var data: PackedByteArray = rgb.get_data()
	var count: int = rgb.get_width() * rgb.get_height()
	var result: PackedByteArray = PackedByteArray()
	result.resize(count * 2)
	var found: Dictionary[int, int] = {}
	for at: int in count:
		var key: int = (data[at * 4] << 16) | (data[at * 4 + 1] << 8) | data[at * 4 + 2]
		if not found.has(key):
			found[key] = Oklab.nearest(Color8(data[at * 4], data[at * 4 + 1], data[at * 4 + 2]), colors, usable)
		result[at * 2] = found[key]
		result[at * 2 + 1] = IndexImage.OPAQUE
	return Image.create_from_data(rgb.get_width(), rgb.get_height(), false, IndexImage.FORMAT, result)


## For each entry of `old_colors`, the nearest of the first `usable` entries of
## `new_colors`: for pixels that do not show (hidden or covered) and the document's
## colour indices.
static func nearest_table(old_colors: PackedColorArray, new_colors: PackedColorArray, usable: int) -> PackedByteArray:
	var table: PackedByteArray = PaletteOps.identity_table()
	for at: int in mini(256, old_colors.size()):
		table[at] = Oklab.nearest(old_colors[at], new_colors, usable)
	return table


## The RGB key of a colour, as nearest_picture() and the rules use it.
static func key_of(color: Color) -> int:
	return (color.r8 << 16) | (color.g8 << 8) | color.b8
