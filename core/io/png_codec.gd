class_name PngCodec
extends RefCounted
## Indexed PNG (colour type 3), read and written with the palette in its order.
## Godot's own loader turns these into RGBA and loses the order, so this reads
## the chunks itself; other PNGs are handed to Image for the editor to quantize.
##
## Reading: bit depths 1, 2, 4 and 8, every row filter, Adam7 interlacing.
## `tRNS` entries under half opacity make their pixels transparent. Fully
## transparent entries at the end of the palette are dropped (writers add one
## there for transparency), so a picture comes back with the palette it was
## saved with.
##
## Writing: the smallest bit depth that holds the palette, filter 0 on every
## row, one IDAT. The zlib stream comes from PackedByteArray.compress() in
## DEFLATE mode, which writes the zlib header and Adler-32 that PNG requires.

const SIGNATURE: PackedByteArray = [137, 80, 78, 71, 13, 10, 26, 10]
const INDEXED: int = 3
const MAX_SIDE: int = 16384
const OPAQUE_FROM: int = 128
## Adam7 passes: first column, first row, column step, row step.
const PASSES: Array[Vector4i] = [
	Vector4i(0, 0, 8, 8), Vector4i(4, 0, 8, 8), Vector4i(0, 4, 4, 8), Vector4i(2, 0, 4, 4),
	Vector4i(0, 2, 2, 4), Vector4i(1, 0, 2, 2), Vector4i(0, 1, 1, 2),
]

const DAMAGED: String = "The PNG file is damaged."

static var _crc_table: PackedInt64Array = PackedInt64Array()


static func is_png(bytes: PackedByteArray) -> bool:
	return bytes.size() >= SIGNATURE.size() and bytes.slice(0, SIGNATURE.size()) == SIGNATURE


static func read(bytes: PackedByteArray) -> PictureContents:
	if not is_png(bytes):
		return PictureContents.failure("This is not a PNG file.")
	var reader: ByteReader = ByteReader.new(bytes, true)
	reader.skip(SIGNATURE.size())
	var header: PackedByteArray = PackedByteArray()
	var plte: PackedByteArray = PackedByteArray()
	var trns: PackedByteArray = PackedByteArray()
	var idat: PackedByteArray = PackedByteArray()
	var ended: bool = false
	while reader.remaining() >= 12 and not ended:
		var length: int = reader.u32()
		var type: String = reader.text(4)
		var data: PackedByteArray = reader.take(length)
		var crc: int = reader.u32()
		if reader.short:
			return PictureContents.failure(DAMAGED)
		if crc32(type.to_ascii_buffer() + data) != crc:
			# Damage in an optional chunk can be passed over; not in the rest.
			if type.unicode_at(0) < 97:
				return PictureContents.failure(DAMAGED)
			continue
		match type:
			"IHDR":
				header = data
			"PLTE":
				plte = data
			"tRNS":
				trns = data
			"IDAT":
				idat.append_array(data)
			"IEND":
				ended = true
	if header.size() != 13:
		return PictureContents.failure(DAMAGED)
	var head: ByteReader = ByteReader.new(header, true)
	var size: Vector2i = Vector2i(head.u32(), head.u32())
	var depth: int = head.u8()
	var color_type: int = head.u8()
	head.skip(2)
	var interlaced: bool = head.u8() == 1
	if size.x < 1 or size.y < 1 or size.x > MAX_SIDE or size.y > MAX_SIDE:
		return PictureContents.failure("The PNG picture's size is not supported.")
	if color_type != INDEXED:
		var image: Image = Image.new()
		if image.load_png_from_buffer(bytes) != OK or image.is_empty():
			return PictureContents.failure(DAMAGED)
		return PictureContents.of_truecolor(image)
	if not [1, 2, 4, 8].has(depth) or plte.is_empty() or plte.size() % 3 != 0:
		return PictureContents.failure(DAMAGED)

	var raw: PackedByteArray = idat.decompress(_raw_size(size, depth, interlaced), FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != _raw_size(size, depth, interlaced):
		return PictureContents.failure(DAMAGED)
	var indices: PackedByteArray = _interlaced_indices(raw, size, depth) if interlaced \
		else _indices(raw, size, depth, 0)
	if indices.size() != size.x * size.y:
		return PictureContents.failure(DAMAGED)

	var contents: PictureContents = PictureContents.new()
	@warning_ignore("integer_division")
	var count: int = plte.size() / 3
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		colors.append(Color8(plte[index * 3], plte[index * 3 + 1], plte[index * 3 + 2]))
	# Per entry: does it show? Entries past tRNS are opaque.
	var shows: PackedByteArray = PackedByteArray()
	shows.resize(256)
	shows.fill(1)
	for index: int in mini(trns.size(), 256):
		shows[index] = 1 if trns[index] >= OPAQUE_FROM else 0
		if trns[index] != 0 and trns[index] != 255:
			contents.warn("Partly see-through colours were made fully opaque or fully transparent.")
	var coverage: PackedByteArray = PackedByteArray()
	coverage.resize(indices.size())
	for at: int in indices.size():
		coverage[at] = 255 if shows[indices[at]] != 0 else 0
	# The writer's extra transparent entries.
	while colors.size() > 1 and colors.size() <= trns.size() and trns[colors.size() - 1] == 0:
		colors.resize(colors.size() - 1)
	var picture: IndexedPicture = IndexedPicture.from_bytes(size, indices, coverage, colors)
	contents.frames.append(picture)
	contents.frame_count = 1
	return contents


static func write(picture: IndexedPicture) -> PackedByteArray:
	var stored: PackedColorArray = picture.stored_colors()
	var needed: int = maxi(stored.size(), picture.highest_index() + 1)
	while stored.size() < needed:
		stored.append(Color.BLACK)
	var depth: int = 8
	for candidate: int in [1, 2, 4]:
		if needed <= 1 << candidate:
			depth = candidate
			break
	var size: Vector2i = picture.size
	var indices: PackedByteArray = picture.indices()
	var row_bytes: int = _row_bytes(size.x, depth)
	var raw: PackedByteArray = PackedByteArray()
	raw.resize((row_bytes + 1) * size.y)
	for y: int in size.y:
		var start: int = y * (row_bytes + 1) + 1
		if depth == 8:
			for x: int in size.x:
				raw[start + x] = indices[y * size.x + x]
		else:
			@warning_ignore("integer_division")
			var per_byte: int = 8 / depth
			for x: int in size.x:
				@warning_ignore("integer_division")
				var at: int = start + x / per_byte
				raw[at] |= indices[y * size.x + x] << (8 - depth * (x % per_byte + 1))

	var file: ByteWriter = ByteWriter.new(true)
	file.put(SIGNATURE)
	var header: ByteWriter = ByteWriter.new(true)
	header.u32(size.x).u32(size.y).u8(depth).u8(INDEXED).u8(0).u8(0).u8(0)
	_chunk(file, "IHDR", header.bytes)
	var plte: PackedByteArray = PackedByteArray()
	for color: Color in stored:
		plte.append_array([color.r8, color.g8, color.b8])
	_chunk(file, "PLTE", plte)
	if picture.transparent_index >= 0:
		var alphas: PackedByteArray = PackedByteArray()
		alphas.resize(picture.transparent_index + 1)
		alphas.fill(255)
		alphas[picture.transparent_index] = 0
		_chunk(file, "tRNS", alphas)
	_chunk(file, "IDAT", raw.compress(FileAccess.COMPRESSION_DEFLATE))
	_chunk(file, "IEND", PackedByteArray())
	return file.bytes


## CRC-32 as PNG (and zip) use it.
static func crc32(data: PackedByteArray) -> int:
	if _crc_table.is_empty():
		_crc_table.resize(256)
		for n: int in 256:
			var c: int = n
			for k: int in 8:
				c = (0xEDB88320 ^ (c >> 1)) if c & 1 else c >> 1
			_crc_table[n] = c
	var crc: int = 0xFFFFFFFF
	for byte: int in data:
		crc = _crc_table[(crc ^ byte) & 0xFF] ^ (crc >> 8)
	return crc ^ 0xFFFFFFFF


static func _chunk(file: ByteWriter, type: String, data: PackedByteArray) -> void:
	file.u32(data.size())
	file.text(type)
	file.put(data)
	file.u32(crc32(type.to_ascii_buffer() + data))


@warning_ignore("integer_division")
static func _row_bytes(width: int, depth: int) -> int:
	return (width * depth + 7) / 8


## Bytes of filtered rows the zlib stream holds.
static func _raw_size(size: Vector2i, depth: int, interlaced: bool) -> int:
	if not interlaced:
		return (_row_bytes(size.x, depth) + 1) * size.y
	var total: int = 0
	for pass_rect: Vector4i in PASSES:
		var pass_size: Vector2i = _pass_size(size, pass_rect)
		if pass_size.x > 0 and pass_size.y > 0:
			total += (_row_bytes(pass_size.x, depth) + 1) * pass_size.y
	return total


@warning_ignore("integer_division")
static func _pass_size(size: Vector2i, pass_rect: Vector4i) -> Vector2i:
	var width: int = (size.x - pass_rect.x + pass_rect.z - 1) / pass_rect.z if size.x > pass_rect.x else 0
	var height: int = (size.y - pass_rect.y + pass_rect.w - 1) / pass_rect.w if size.y > pass_rect.y else 0
	return Vector2i(width, height)


## Unfilters `size.y` rows starting at `offset` and unpacks them to one index per
## pixel; empty when a row has an unknown filter.
static func _indices(raw: PackedByteArray, size: Vector2i, depth: int, offset: int) -> PackedByteArray:
	var row_bytes: int = _row_bytes(size.x, depth)
	var previous: PackedByteArray = PackedByteArray()
	previous.resize(row_bytes)
	var result: PackedByteArray = PackedByteArray()
	result.resize(size.x * size.y)
	for y: int in size.y:
		var start: int = offset + y * (row_bytes + 1)
		var filter: int = raw[start]
		var row: PackedByteArray = raw.slice(start + 1, start + 1 + row_bytes)
		match filter:
			0:
				pass
			1:
				for x: int in range(1, row_bytes):
					row[x] = (row[x] + row[x - 1]) & 0xFF
			2:
				for x: int in row_bytes:
					row[x] = (row[x] + previous[x]) & 0xFF
			3:
				for x: int in row_bytes:
					var left: int = row[x - 1] if x > 0 else 0
					row[x] = (row[x] + ((left + previous[x]) >> 1)) & 0xFF
			4:
				for x: int in row_bytes:
					var left: int = row[x - 1] if x > 0 else 0
					var corner: int = previous[x - 1] if x > 0 else 0
					row[x] = (row[x] + _paeth(left, previous[x], corner)) & 0xFF
			_:
				return PackedByteArray()
		previous = row
		var out: int = y * size.x
		if depth == 8:
			for x: int in size.x:
				result[out + x] = row[x]
		else:
			@warning_ignore("integer_division")
			var per_byte: int = 8 / depth
			var mask: int = (1 << depth) - 1
			for x: int in size.x:
				@warning_ignore("integer_division")
				result[out + x] = row[x / per_byte] >> (8 - depth * (x % per_byte + 1)) & mask
	return result


static func _interlaced_indices(raw: PackedByteArray, size: Vector2i, depth: int) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	result.resize(size.x * size.y)
	var offset: int = 0
	for pass_rect: Vector4i in PASSES:
		var pass_size: Vector2i = _pass_size(size, pass_rect)
		if pass_size.x == 0 or pass_size.y == 0:
			continue
		var part: PackedByteArray = _indices(raw, pass_size, depth, offset)
		if part.is_empty():
			return PackedByteArray()
		for y: int in pass_size.y:
			for x: int in pass_size.x:
				var target: Vector2i = Vector2i(pass_rect.x + x * pass_rect.z, pass_rect.y + y * pass_rect.w)
				result[target.y * size.x + target.x] = part[y * pass_size.x + x]
		offset += (_row_bytes(pass_size.x, depth) + 1) * pass_size.y
	return result


static func _paeth(left: int, up: int, corner: int) -> int:
	var estimate: int = left + up - corner
	var to_left: int = absi(estimate - left)
	var to_up: int = absi(estimate - up)
	var to_corner: int = absi(estimate - corner)
	if to_left <= to_up and to_left <= to_corner:
		return left
	return up if to_up <= to_corner else corner
