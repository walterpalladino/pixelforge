class_name BmpCodec
extends RefCounted
## Windows bitmaps with a palette.
##
## Reading: 1-, 4- and 8-bit pictures, uncompressed or RLE4 / RLE8, bottom-up or
## top-down, Windows (40 bytes and later) and OS/2 (12 bytes) headers. Pixels an
## RLE picture skips are transparent. 16-, 24- and 32-bit pictures are handed to
## Image for the editor to quantize.
##
## Writing: 8-bit, uncompressed, bottom-up, with the palette at its real length
## (biClrUsed). BMP has no transparency: the exporter fills transparent pixels.

const HEADER_SIZE: int = 14
const INFO_SIZE: int = 40
const CORE_SIZE: int = 12
const RGB: int = 0
const RLE8: int = 1
const RLE4: int = 2
const MAX_SIDE: int = 16384
## 72 dots per inch.
const PIXELS_PER_METRE: int = 2835

const DAMAGED: String = "The BMP file is damaged."


static func is_bmp(bytes: PackedByteArray) -> bool:
	return bytes.size() >= HEADER_SIZE + CORE_SIZE and bytes[0] == 0x42 and bytes[1] == 0x4D


static func read(bytes: PackedByteArray) -> PictureContents:
	if not is_bmp(bytes):
		return PictureContents.failure("This is not a BMP file.")
	var reader: ByteReader = ByteReader.new(bytes)
	reader.skip(10)
	var pixel_start: int = reader.u32()
	var info_size: int = reader.u32()
	var width: int = 0
	var height: int = 0
	var depth: int = 0
	var compression: int = RGB
	var used: int = 0
	var entry_size: int = 4
	if info_size == CORE_SIZE:
		width = reader.u16()
		height = reader.i16()
		reader.skip(2)
		depth = reader.u16()
		entry_size = 3
	elif info_size >= INFO_SIZE:
		width = reader.i32()
		height = reader.i32()
		reader.skip(2)
		depth = reader.u16()
		compression = reader.u32()
		reader.skip(12)
		used = reader.u32()
	else:
		return PictureContents.failure(DAMAGED)
	if reader.short:
		return PictureContents.failure(DAMAGED)
	if depth > 8:
		var image: Image = Image.new()
		if image.load_bmp_from_buffer(bytes) != OK or image.is_empty():
			return PictureContents.failure("This kind of BMP picture is not supported.")
		return PictureContents.of_truecolor(image)
	var top_down: bool = height < 0
	var size: Vector2i = Vector2i(width, absi(height))
	if not [1, 4, 8].has(depth) or size.x < 1 or size.y < 1 or size.x > MAX_SIDE or size.y > MAX_SIDE:
		return PictureContents.failure("This kind of BMP picture is not supported.")
	if compression != RGB and not (compression == RLE8 and depth == 8) and not (compression == RLE4 and depth == 4):
		return PictureContents.failure("The BMP picture is packed in an unknown way.")

	var count: int = used if used > 0 and used <= 1 << depth else 1 << depth
	reader.position = HEADER_SIZE + info_size
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		var blue: int = reader.u8()
		var green: int = reader.u8()
		var red: int = reader.u8()
		if entry_size == 4:
			reader.skip(1)
		colors.append(Color8(red, green, blue))
	if reader.short:
		return PictureContents.failure(DAMAGED)

	var indices: PackedByteArray = PackedByteArray()
	indices.resize(size.x * size.y)
	var coverage: PackedByteArray = PackedByteArray()
	coverage.resize(size.x * size.y)
	coverage.fill(255)
	var data: PackedByteArray = bytes.slice(pixel_start)
	if compression == RGB:
		@warning_ignore("integer_division")
		var row_size: int = (size.x * depth + 31) / 32 * 4
		if data.size() < row_size * size.y:
			return PictureContents.failure(DAMAGED)
		@warning_ignore("integer_division")
		var per_byte: int = 8 / depth
		var mask: int = (1 << depth) - 1
		for row: int in size.y:
			var y: int = row if top_down else size.y - 1 - row
			var start: int = row * row_size
			for x: int in size.x:
				@warning_ignore("integer_division")
				var byte: int = data[start + x / per_byte]
				indices[y * size.x + x] = byte >> (8 - depth * (x % per_byte + 1)) & mask
	else:
		coverage.fill(0)
		_unpack_rle(data, size, top_down, compression == RLE4, indices, coverage)
	return PictureContents.of_picture(IndexedPicture.from_bytes(size, indices, coverage, colors))


static func write(picture: IndexedPicture) -> PackedByteArray:
	var size: Vector2i = picture.size
	var colors: PackedColorArray = picture.colors.duplicate()
	while colors.size() < picture.highest_index() + 1:
		colors.append(Color.BLACK)
	@warning_ignore("integer_division")
	var row_size: int = (size.x + 3) / 4 * 4
	var pixel_start: int = HEADER_SIZE + INFO_SIZE + colors.size() * 4
	var file: ByteWriter = ByteWriter.new()
	file.text("BM").u32(pixel_start + row_size * size.y).u32(0).u32(pixel_start)
	file.u32(INFO_SIZE).u32(size.x).u32(size.y).u16(1).u16(8).u32(RGB).u32(row_size * size.y)
	file.u32(PIXELS_PER_METRE).u32(PIXELS_PER_METRE).u32(colors.size()).u32(0)
	for color: Color in colors:
		file.u8(color.b8).u8(color.g8).u8(color.r8).u8(0)
	var indices: PackedByteArray = picture.indices()
	for row: int in size.y:
		var y: int = size.y - 1 - row
		file.put(indices.slice(y * size.x, (y + 1) * size.x))
		file.zeros(row_size - size.x)
	return file.bytes


## RLE8 / RLE4: a count and a value (two nibbles alternating for RLE4), or an
## escape: 0 end of row, 1 end of picture, 2 move by (dx, dy), n ≥ 3 that many
## pixels copied as they are (padded to 16 bits).
static func _unpack_rle(data: PackedByteArray, size: Vector2i, top_down: bool, nibbles: bool,
		indices: PackedByteArray, coverage: PackedByteArray) -> void:
	var x: int = 0
	var row: int = 0
	var at: int = 0
	while at + 1 < data.size() and row < size.y:
		var count: int = data[at]
		var value: int = data[at + 1]
		at += 2
		if count > 0:
			for step: int in count:
				var index: int = value
				if nibbles:
					index = value >> 4 if step % 2 == 0 else value & 0x0F
				_put(size, top_down, x, row, index, indices, coverage)
				x += 1
			continue
		match value:
			0:
				x = 0
				row += 1
			1:
				return
			2:
				if at + 1 >= data.size():
					return
				x += data[at]
				row += data[at + 1]
				at += 2
			_:
				for step: int in value:
					var index: int = 0
					if nibbles:
						@warning_ignore("integer_division")
						var byte: int = data[at + step / 2] if at + step / 2 < data.size() else 0
						index = byte >> 4 if step % 2 == 0 else byte & 0x0F
					else:
						index = data[at + step] if at + step < data.size() else 0
					_put(size, top_down, x, row, index, indices, coverage)
					x += 1
				@warning_ignore("integer_division")
				var used: int = (value + 1) / 2 if nibbles else value
				at += used + (used & 1)


static func _put(size: Vector2i, top_down: bool, x: int, row: int, index: int,
		indices: PackedByteArray, coverage: PackedByteArray) -> void:
	if x < 0 or x >= size.x or row < 0 or row >= size.y:
		return
	var y: int = row if top_down else size.y - 1 - row
	indices[y * size.x + x] = index
	coverage[y * size.x + x] = 255
