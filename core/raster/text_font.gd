class_name TextFont
extends RefCounted
## One font at one size, as letters without in-between shades: each glyph is an
## ink mask, where a pixel is ink when the font covers at least half of it.
##
## Two kinds of font. A FontFile (TrueType, OpenType, BMFont, or the imported
## pixel font) is drawn through Godot's TextServer with antialiasing, hinting and
## subpixel positioning off, and its glyphs are read straight from the server's
## glyph pages: no scene and no GPU round trip, so it works in headless tests
## (ported from TweenVision's TextFont, MIT). An image-grid font is a picture of
## letters in equal cells and is read pixel by pixel.
##
## Bitmap fonts draw at their own size times a whole factor near the asked size.
## Letters a font lacks come from `fallback`, when one is given.

class Glyph:
	extends RefCounted
	## LA8, opaque where there is ink; null for none (spaces, missing letters).
	var mask: Image = null
	## Of the mask's top-left corner, from the pen at the top of the line.
	var offset: Vector2i = Vector2i.ZERO
	## How far the pen moves on.
	var advance: int = 0


## Coverage from which a pixel counts as ink (half).
const INK: int = 128

var ascent: int = 0
var line_height: int = 0
## Letters this font lacks are taken from here (null for none).
var fallback: TextFont = null

var _rid: RID = RID()
var _size: int = 8
var _scale: int = 1
## For image-grid fonts.
var _grid: Image = null
var _cell: Vector2i = Vector2i.ONE
var _first_code: int = 32
var _columns: int = 1
var _rows: int = 1
var _glyphs: Dictionary[int, Glyph] = {}


## A font file at `size` pixels. It should have antialiasing, hinting and
## subpixel positioning off (see prepare()).
static func from_file(file: FontFile, size: int) -> TextFont:
	var font: TextFont = TextFont.new()
	font._rid = file.get_rids()[0]
	font._size = maxi(1, size)
	if file.fixed_size > 0:
		font._size = file.fixed_size
		font._scale = maxi(1, roundi(float(size) / file.fixed_size))
	font.ascent = roundi(file.get_ascent(font._size)) * font._scale
	font.line_height = font.ascent + roundi(file.get_descent(font._size)) * font._scale
	return font


## A picture of letters in cells of `cell` pixels, left to right and top to
## bottom from character `first_code`, drawn at about `size` pixels high (a whole
## multiple of the cell). Ink is where the picture is at least half opaque; in a
## picture with no transparency, where its lightness differs from the top-left
## pixel's (the background) by being on the other side of half.
static func from_grid(picture: Image, cell: Vector2i, first_code: int, size: int) -> TextFont:
	var font: TextFont = TextFont.new()
	font._grid = _ink_of(picture)
	font._cell = cell.max(Vector2i.ONE)
	font._first_code = first_code
	@warning_ignore("integer_division")
	font._columns = maxi(1, picture.get_width() / font._cell.x)
	@warning_ignore("integer_division")
	font._rows = maxi(1, picture.get_height() / font._cell.y)
	font._scale = maxi(1, roundi(float(size) / font._cell.y))
	font.ascent = font._cell.y * font._scale
	font.line_height = font.ascent
	return font


## Turns off what would put shades or uneven placement into the letters.
static func prepare(file: FontFile) -> void:
	file.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	file.hinting = TextServer.HINTING_NONE
	file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	file.generate_mipmaps = false
	file.multichannel_signed_distance_field = false


func glyph(code: int) -> Glyph:
	if not _glyphs.has(code):
		_glyphs[code] = _make(code)
	return _glyphs[code]


## Whether the font itself has a letter for `code`.
func has_letter(code: int) -> bool:
	return _own(code).mask != null


func _make(code: int) -> Glyph:
	var own: Glyph = _own(code)
	if own.mask != null or code <= 32 or fallback == null:
		return own
	var other: Glyph = fallback.glyph(code)
	if other.mask == null:
		return own
	var borrowed: Glyph = Glyph.new()
	borrowed.mask = other.mask
	borrowed.advance = other.advance
	# On the same baseline.
	borrowed.offset = other.offset + Vector2i(0, ascent - fallback.ascent)
	return borrowed


func _own(code: int) -> Glyph:
	if _grid != null:
		return _grid_glyph(code)
	var server: TextServer = TextServerManager.get_primary_interface()
	var result: Glyph = Glyph.new()
	var index: int = server.font_get_glyph_index(_rid, _size, code, 0)
	var size: Vector2i = Vector2i(_size, 0)
	server.font_render_glyph(_rid, size, index)
	result.advance = roundi(server.font_get_glyph_advance(_rid, _size, index).x) * _scale
	var place: Rect2i = Rect2i(server.font_get_glyph_uv_rect(_rid, size, index))
	var page: int = server.font_get_glyph_texture_idx(_rid, size, index)
	# Glyph 0 is the box that stands for a missing letter.
	if page < 0 or not place.has_area() or code <= 32 or index == 0:
		return result
	var shades: Image = server.font_get_texture_image(_rid, size, page).get_region(place)
	var corner: Vector2i = Vector2i(server.font_get_glyph_offset(_rid, size, index).round())
	_set_mask(result, _thresholded(shades), corner * _scale + Vector2i(0, ascent))
	return result


func _grid_glyph(code: int) -> Glyph:
	var result: Glyph = Glyph.new()
	result.advance = _cell.x * _scale
	var at: int = code - _first_code
	if at < 0 or at >= _columns * _rows or code <= 32:
		return result
	@warning_ignore("integer_division")
	var cell: Rect2i = Rect2i(Vector2i(at % _columns, at / _columns) * _cell, _cell)
	_set_mask(result, _grid.get_region(cell), Vector2i.ZERO)
	return result


## Crops `ink` to its inked part, enlarges it by the scale, and places it.
func _set_mask(to: Glyph, ink: Image, corner: Vector2i) -> void:
	var used: Rect2i = ink.get_used_rect()
	if not used.has_area():
		return
	var mask: Image = ink.get_region(used)
	if _scale > 1:
		mask.resize(mask.get_width() * _scale, mask.get_height() * _scale, Image.INTERPOLATE_NEAREST)
	to.mask = mask
	to.offset = corner + used.position * _scale


## LA8 with alpha 255 where the picture is ink, as get_used_rect() wants. Glyph
## pages keep coverage in alpha.
static func _thresholded(shades: Image) -> Image:
	var source: Image = shades.duplicate() as Image
	source.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = source.get_data()
	var ink: PackedByteArray = PackedByteArray()
	@warning_ignore("integer_division")
	ink.resize(data.size() / 2)
	for at: int in range(3, data.size(), 4):
		if data[at] >= INK:
			@warning_ignore("integer_division")
			ink[at / 2] = 255
			@warning_ignore("integer_division")
			ink[at / 2 - 1] = 255
	return Image.create_from_data(source.get_width(), source.get_height(), false, Image.FORMAT_LA8, ink)


## LA8 ink of a grid picture (see from_grid()).
static func _ink_of(picture: Image) -> Image:
	var source: Image = picture.duplicate() as Image
	source.convert(Image.FORMAT_RGBA8)
	var data: PackedByteArray = source.get_data()
	var see_through: bool = false
	for at: int in range(3, data.size(), 4):
		if data[at] < 255:
			see_through = true
			break
	var background_light: bool = data.size() >= 4 and _light(data, 0)
	var ink: PackedByteArray = PackedByteArray()
	@warning_ignore("integer_division")
	ink.resize(data.size() / 2)
	for at: int in range(0, data.size(), 4):
		var inked: bool = data[at + 3] >= INK if see_through else _light(data, at) != background_light
		if inked:
			@warning_ignore("integer_division")
			ink[at / 2] = 255
			@warning_ignore("integer_division")
			ink[at / 2 + 1] = 255
	return Image.create_from_data(source.get_width(), source.get_height(), false, Image.FORMAT_LA8, ink)


static func _light(data: PackedByteArray, at: int) -> bool:
	return data[at] * 299 + data[at + 1] * 587 + data[at + 2] * 114 >= 128 * 1000
