class_name TextStyle
extends RefCounted
## What a text is and how it is drawn: the string, the font, the size, spacing,
## the outline, where it sits and in which palette indices. A Text layer keeps
## one and draws its pixels from it again whenever it changes. Styles are values:
## change a clone(), not one in use.
##
## The font is a reference (decision D-05): a built-in font by id, a font of the
## computer by family name, or a font file embedded in the document by its id
## (see EmbeddedFont).

enum Source { BUILTIN, SYSTEM, EMBEDDED }

## The built-in fonts: the pixel UI font (D-04) and Godot's own Sans.
const PIXEL: String = "pixel"
const SANS: String = "sans"
const MIN_SIZE: int = 4
const MAX_SIZE: int = 256
const MIN_SPACING: int = -16
const MAX_SPACING: int = 64

var text: String = ""
var source: Source = Source.BUILTIN
## Built-in id, system family name, or embedded font id.
var font_id: String = PIXEL
## Height in pixels the font is drawn at. Bitmap fonts draw at whole multiples
## of their own size.
var size: int = 8:
	set(value):
		size = clampi(value, MIN_SIZE, MAX_SIZE)
## Extra pixels between letters and between lines (may be negative).
var letter_spacing: int = 0:
	set(value):
		letter_spacing = clampi(value, MIN_SPACING, MAX_SPACING)
var line_spacing: int = 0:
	set(value):
		line_spacing = clampi(value, MIN_SPACING, MAX_SPACING)
## A 1-pixel ring around the letters in outline_index.
var outline: bool = false
## The top-left corner of the first line, in document pixels.
var position: Vector2i = Vector2i.ZERO
var index: int = 1:
	set(value):
		index = clampi(value, 0, 255)
var outline_index: int = 0:
	set(value):
		outline_index = clampi(value, 0, 255)


func clone() -> TextStyle:
	var copy: TextStyle = TextStyle.new()
	copy.text = text
	copy.source = source
	copy.font_id = font_id
	copy.size = size
	copy.letter_spacing = letter_spacing
	copy.line_spacing = line_spacing
	copy.outline = outline
	copy.position = position
	copy.index = index
	copy.outline_index = outline_index
	return copy


func equals(other: TextStyle) -> bool:
	return other != null and other.text == text and other.source == source and other.font_id == font_id \
		and other.size == size and other.letter_spacing == letter_spacing and other.line_spacing == line_spacing \
		and other.outline == outline and other.position == position and other.index == index \
		and other.outline_index == outline_index


## Whether the font is the same as `other`'s.
func same_font(other: TextStyle) -> bool:
	return other.source == source and other.font_id == font_id


## Uses the built-in pixel font, as when the chosen font is missing.
func use_default_font() -> void:
	source = Source.BUILTIN
	font_id = PIXEL
