class_name TextRasterizer
extends RefCounted
## Draws a TextStyle with a TextFont as indexed pixels: every ink pixel takes the
## style's index and nothing else is written, so no stray colours enter the
## palette. With the outline on, the pixels touching the ink (all eight
## neighbours) that are not ink take the outline index.
##
## Lines break only at "\n". Each letter moves the pen by its advance plus the
## letter spacing; each line moves down by the font's line height plus the line
## spacing. The first line's top-left corner is the style's position.


## What draw() made.
class Result:
	extends RefCounted
	## RG8, or null when nothing is inked.
	var image: Image = null
	## Where the image's top-left corner goes, in document pixels.
	var at: Vector2i = Vector2i.ZERO
	## The text's box: every line's full height and pen run, outline included,
	## at least one pixel wide. For the overlay while editing.
	var box: Rect2i = Rect2i()


static func draw(style: TextStyle, font: TextFont) -> Result:
	var result: Result = Result.new()
	var lines: PackedStringArray = style.text.split("\n")
	var step: int = font.line_height + style.line_spacing
	var masks: Array[Image] = []
	var places: Array[Vector2i] = []
	var inked: Rect2i = Rect2i()
	var widest: int = 1
	for row: int in lines.size():
		var pen: int = 0
		var line: String = lines[row]
		for at: int in line.length():
			var glyph: TextFont.Glyph = font.glyph(line.unicode_at(at))
			if glyph.mask != null:
				var place: Vector2i = Vector2i(pen, row * step) + glyph.offset
				masks.append(glyph.mask)
				places.append(place)
				var area: Rect2i = Rect2i(place, glyph.mask.get_size())
				inked = area if not inked.has_area() else inked.merge(area)
			pen += glyph.advance + style.letter_spacing
		widest = maxi(widest, pen - style.letter_spacing if not line.is_empty() else 1)
	var ring: int = 1 if style.outline else 0
	var box: Rect2i = Rect2i(0, 0, widest, maxi(1, (lines.size() - 1) * step + font.line_height))
	if inked.has_area():
		box = box.merge(inked)
	result.box = Rect2i(style.position + box.position, box.size).grow(ring)
	if not inked.has_area():
		return result
	var area: Rect2i = inked.grow(ring)
	var ink: Image = Image.create_empty(area.size.x, area.size.y, false, Image.FORMAT_LA8)
	for at: int in masks.size():
		ink.blend_rect(masks[at], Rect2i(Vector2i.ZERO, masks[at].get_size()), places[at] - area.position)
	result.image = _indexed(ink, style, ring > 0)
	result.at = style.position + area.position
	return result


## Where the caret stands before character `at` of the text (or after the last):
## a 1-pixel wide rectangle as high as a line, in document pixels.
static func caret(style: TextStyle, font: TextFont, at: int) -> Rect2i:
	var before: String = style.text.substr(0, clampi(at, 0, style.text.length()))
	var row: int = before.count("\n")
	var line: String = before.substr(before.rfind("\n") + 1)
	var pen: int = 0
	for index: int in line.length():
		pen += font.glyph(line.unicode_at(index)).advance + style.letter_spacing
	var top: int = row * (font.line_height + style.line_spacing)
	return Rect2i(style.position + Vector2i(pen, top), Vector2i(1, maxi(1, font.line_height)))


## RG8 from LA8 ink: ink in the style's index, the ring around it (when asked)
## in the outline index, the rest transparent.
static func _indexed(ink: Image, style: TextStyle, ring: bool) -> Image:
	var size: Vector2i = ink.get_size()
	var source: PackedByteArray = ink.get_data()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size.x * size.y * 2)
	for y: int in size.y:
		for x: int in size.x:
			var at: int = y * size.x + x
			if source[at * 2 + 1] >= TextFont.INK:
				bytes[at * 2] = style.index
				bytes[at * 2 + 1] = IndexImage.OPAQUE
			elif ring and _touches_ink(source, size, x, y):
				bytes[at * 2] = style.outline_index
				bytes[at * 2 + 1] = IndexImage.OPAQUE
	return Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, bytes)


static func _touches_ink(source: PackedByteArray, size: Vector2i, x: int, y: int) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var nx: int = x + dx
			var ny: int = y + dy
			if nx >= 0 and ny >= 0 and nx < size.x and ny < size.y and source[(ny * size.x + nx) * 2 + 1] >= TextFont.INK:
				return true
	return false
