class_name IndexImage
extends RefCounted
## Helpers for the pictures every layer stores: one palette index per pixel.
##
## The format is RG8. R holds the palette index (0–255) and G the coverage: 0 for
## transparent, 255 for opaque, never anything in between. This keeps all 256
## palette entries usable instead of giving one up as "the transparent colour".
##
## A transparent pixel is always stored as (0, 0), so two pictures that look the
## same also hold the same bytes.

const FORMAT: Image.Format = Image.FORMAT_RG8
const OPAQUE: int = 255
const TRANSPARENT: int = 0
## Marks an empty pixel in index lists.
const EMPTY: int = -1


## A fully transparent picture.
static func create(size: Vector2i) -> Image:
	return Image.create_empty(size.x, size.y, false, FORMAT)


## From one palette index per pixel, row by row. EMPTY leaves a pixel transparent.
static func from_indices(indices: PackedInt32Array, size: Vector2i) -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	for at: int in mini(indices.size(), size.x * size.y):
		if indices[at] != EMPTY:
			data[at * 2] = clampi(indices[at], 0, 255)
			data[at * 2 + 1] = OPAQUE
	return Image.create_from_data(size.x, size.y, false, FORMAT, data)


## One palette index per pixel, row by row; EMPTY where transparent.
static func to_indices(picture: Image) -> PackedInt32Array:
	var data: PackedByteArray = picture.get_data()
	var indices: PackedInt32Array = PackedInt32Array()
	@warning_ignore("integer_division")
	indices.resize(data.size() / 2)
	for at: int in indices.size():
		indices[at] = data[at * 2] if data[at * 2 + 1] != TRANSPARENT else EMPTY
	return indices


static func get_index(picture: Image, x: int, y: int) -> int:
	return roundi(picture.get_pixel(x, y).r * 255.0)


static func get_coverage(picture: Image, x: int, y: int) -> int:
	return roundi(picture.get_pixel(x, y).g * 255.0)


## Writes one pixel. Any coverage above 0 counts as opaque.
static func put(picture: Image, x: int, y: int, index: int, coverage: int) -> void:
	picture.set_pixel(x, y, encode(index, coverage))


## The colour that stores an index and coverage in an RG8 picture.
static func encode(index: int, coverage: int) -> Color:
	if coverage <= TRANSPARENT:
		return Color(0.0, 0.0, 0.0)
	return Color(clampi(index, 0, 255) / 255.0, 1.0, 0.0)


## A copy of part of the picture, for undo.
static func read_rect(picture: Image, rect: Rect2i) -> Image:
	return picture.get_region(rect)


## Puts back a part saved with read_rect().
static func write_rect(picture: Image, part: Image, at: Vector2i) -> void:
	picture.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), at)


static func same(a: Image, b: Image) -> bool:
	return a.get_size() == b.get_size() and a.get_format() == b.get_format() and a.get_data() == b.get_data()


## A short text that differs between pictures.
static func fingerprint(picture: Image) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(var_to_bytes(picture.get_size()))
	context.update(picture.get_data())
	return context.finish().hex_encode().left(12)
