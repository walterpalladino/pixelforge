class_name AttributePicture
extends RefCounted
## What attribute views (M7-05, M7-08) read and change: the picture as exported
## (TargetCheck.picture_of(): RG8, clear pixels show `background`), the palette's
## colours to draw in, and what the target keeps per cell (TargetCells: the ZX
## Spectrum's ink, paper and FLASH), or null when the mode keeps none.
##
## Views change pixels with set_index() (written pixels are opaque) and `cells`
## in place; the caller compares before and after and writes the differences.

var background: int
var colors: PackedColorArray
var cells: TargetCells
## For formats that keep more than the pixels (M7-18: Amiga ILBM), filled by the
## export: the screen the document is for, the cycle ranges to store (empty when
## the layers' cycling cannot be stored) and whether palette blending changes
## the colours over time.
var screen_id: StringName = &""
var ranges: Array[CycleRange] = []
var blended: bool = false
var size: Vector2i:
	get:
		return _size
## The picture as it is now, with the changes made.
var picture: Image:
	get:
		return Image.create_from_data(_size.x, _size.y, false, IndexImage.FORMAT, _data)
## The picture's bytes as they are now (RG8).
var data: PackedByteArray:
	get:
		return _data

var _size: Vector2i
var _data: PackedByteArray


func _init(exported: Image, background_index: int, palette_colors: PackedColorArray = PackedColorArray(),
		kept: TargetCells = null) -> void:
	_size = exported.get_size()
	_data = exported.get_data()
	background = background_index
	colors = palette_colors
	cells = kept


## The document as `mode` sees it (mode may be null: no cells).
static func of(document: Document, mode: TargetMode) -> AttributePicture:
	return AttributePicture.new(TargetCheck.picture_of(document), document.background_index,
		document.get_palette().get_colors(), TargetCheck.cells_of(document, mode))


## The entry pixel (x, y) shows: its own, or the background where it is clear.
func index_at(x: int, y: int) -> int:
	var at: int = (y * _size.x + x) * 2
	return _data[at] if _data[at + 1] != 0 else background


## Paints pixel (x, y) entry `index`, opaque.
func set_index(x: int, y: int, index: int) -> void:
	var at: int = (y * _size.x + x) * 2
	_data[at] = index
	_data[at + 1] = IndexImage.OPAQUE


## How many pixels of `place` show each entry (256 counts).
func counts_in(place: Rect2i) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(256)
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			counts[index_at(x, y)] += 1
	return counts


## Entry `index`'s colour, opaque (black past the palette's end).
func color_of(index: int) -> Color:
	var color: Color = colors[index] if index >= 0 and index < colors.size() else Color.BLACK
	color.a = 1.0
	return color
