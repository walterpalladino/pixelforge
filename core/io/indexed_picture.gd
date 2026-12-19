class_name IndexedPicture
extends RefCounted
## One indexed picture as the image codecs read and write it: palette indices
## with coverage (RG8, as layers store them) and the colours in file order.
##
## Readers give pictures with coverage 0 where the file is transparent (index 0
## there). Writers take `transparent_index` as the entry to store transparent
## pixels with: `colors.size()` asks for one extra entry after the palette, and
## -1 means the picture has no transparent pixel (the exporter filled them).

var size: Vector2i = Vector2i.ZERO
## RG8: R = index, G = coverage (0 or 255).
var pixels: Image = null
## The palette, in the file's order.
var colors: PackedColorArray = PackedColorArray()
var transparent_index: int = -1
## Colour cycling ranges (ILBM CRNG / CCRT).
var ranges: Array[CycleRange] = []
## Width : height of one pixel (ILBM xAspect / yAspect).
var pixel_aspect: float = 1.0
## How long the frame shows, in hundredths of a second (GIF).
var delay: int = 0
## The Amiga display mode an ILBM names (its CAMG chunk), or -1 when it names
## none; target profiles read it (M7-17: Extra Half-Brite opens as that mode).
var display_mode: int = -1
## Whether it was read from an IFF "PBM " (one byte per pixel: Deluxe Paint IIe on
## the PC); PC VGA reads it (M7-25: a 320×200 PBM opens as mode 13h).
var chunky: bool = false
## The bitplanes an ILBM stored (BMHD nPlanes), or 0 for other files; PC VGA
## reads it (M7-27: Deluxe Paint II's 8-plane 320×200 pictures open as mode 13h).
var bitplanes: int = 0


static func create(picture_size: Vector2i, palette: PackedColorArray) -> IndexedPicture:
	var made: IndexedPicture = IndexedPicture.new()
	made.size = picture_size
	made.pixels = IndexImage.create(picture_size)
	made.colors = palette
	return made


## From one index per pixel (row by row) and a coverage per pixel (255 = opaque).
static func from_bytes(picture_size: Vector2i, index_bytes: PackedByteArray, coverage: PackedByteArray,
		palette: PackedColorArray) -> IndexedPicture:
	var data: PackedByteArray = PackedByteArray()
	data.resize(index_bytes.size() * 2)
	for at: int in index_bytes.size():
		var opaque: bool = coverage[at] != 0
		data[at * 2] = index_bytes[at] if opaque else 0
		data[at * 2 + 1] = IndexImage.OPAQUE if opaque else IndexImage.TRANSPARENT
	var made: IndexedPicture = IndexedPicture.new()
	made.size = picture_size
	made.pixels = Image.create_from_data(picture_size.x, picture_size.y, false, IndexImage.FORMAT, data)
	made.colors = palette
	return made


## One index per pixel, row by row, for writers: transparent pixels hold
## `transparent_index` when there is one.
func indices() -> PackedByteArray:
	var data: PackedByteArray = pixels.get_data()
	var result: PackedByteArray = PackedByteArray()
	result.resize(size.x * size.y)
	var hole: int = maxi(transparent_index, 0)
	for at: int in result.size():
		result[at] = data[at * 2] if data[at * 2 + 1] != 0 else hole
	return result


## Whether any pixel is transparent.
func has_transparency() -> bool:
	var data: PackedByteArray = pixels.get_data()
	for at: int in range(1, data.size(), 2):
		if data[at] == 0:
			return true
	return false


## The highest index an opaque pixel uses, or -1 when none is opaque.
func highest_index() -> int:
	var data: PackedByteArray = pixels.get_data()
	var highest: int = -1
	for at: int in range(0, data.size(), 2):
		if data[at + 1] != 0 and data[at] > highest:
			highest = data[at]
	return highest


## The entries a writer stores: the palette, plus the transparent entry (black)
## when `transparent_index` asks for one after it.
func stored_colors() -> PackedColorArray:
	var stored: PackedColorArray = colors.duplicate()
	if transparent_index >= stored.size():
		while stored.size() <= transparent_index:
			stored.append(Color.BLACK)
	return stored


## The picture in its colours, transparent where coverage is 0 (indices past the
## palette show black).
func to_rgba() -> Image:
	var data: PackedByteArray = pixels.get_data()
	var out: PackedByteArray = PackedByteArray()
	out.resize(size.x * size.y * 4)
	for at: int in size.x * size.y:
		if data[at * 2 + 1] == 0:
			continue
		var index: int = data[at * 2]
		var color: Color = colors[index] if index < colors.size() else Color.BLACK
		out[at * 4] = color.r8
		out[at * 4 + 1] = color.g8
		out[at * 4 + 2] = color.b8
		out[at * 4 + 3] = 255
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, out)


## The same pixels and colours (ranges are shared, as readers make new ones).
func clone() -> IndexedPicture:
	var copy: IndexedPicture = IndexedPicture.new()
	copy.size = size
	copy.pixels = pixels.duplicate() as Image
	copy.colors = colors.duplicate()
	copy.transparent_index = transparent_index
	copy.ranges = ranges.duplicate()
	copy.pixel_aspect = pixel_aspect
	copy.delay = delay
	copy.display_mode = display_mode
	copy.chunky = chunky
	copy.bitplanes = bitplanes
	return copy
