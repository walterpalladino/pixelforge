class_name PcxCodec
extends RefCounted
## ZSoft PC Paintbrush pictures.
##
## Reading: 8-bit (256-colour palette at the end of the file), 1-, 2- and 4-bit
## with the header's 16 colours, 1-bit in up to 4 planes (EGA), RLE or not.
## 24-bit pictures (3 planes of 8 bits) are handed back as truecolour.
##
## Writing: 8-bit, RLE, the 256-colour palette at the end. PCX always stores 256
## entries, so the palette's real length goes in the header's unused bytes
## ("PF" and a count at byte 74), which other programs ignore. PCX has no
## transparency: the exporter fills transparent pixels. write_planar() (M7-25, VGA
## mode 12h) writes 16 colours as EGA/VGA programs keep them: 1 bit in 4 planes,
## the colours in the header.
## Colours are stored at 8 bits. VGA programs load them into the DAC as value >> 2:
## a colour at 6 bits per channel (v × 255 / 63, rounded) gives back exactly v.

const HEADER_SIZE: int = 128
const MANUFACTURER: int = 0x0A
const VGA_MARK: int = 0x0C
const VGA_PALETTE_SIZE: int = 769
const MARK_AT: int = 74
const MAX_SIDE: int = 16384

const DAMAGED: String = "The PCX file is damaged."


static func is_pcx(bytes: PackedByteArray) -> bool:
	return bytes.size() > HEADER_SIZE and bytes[0] == MANUFACTURER and bytes[1] <= 5 and bytes[2] <= 1


static func read(bytes: PackedByteArray) -> PictureContents:
	if not is_pcx(bytes):
		return PictureContents.failure("This is not a PCX file.")
	var reader: ByteReader = ByteReader.new(bytes)
	reader.skip(2)
	var encoded: bool = reader.u8() == 1
	var depth: int = reader.u8()
	var low: Vector2i = Vector2i(reader.u16(), reader.u16())
	var high: Vector2i = Vector2i(reader.u16(), reader.u16())
	reader.skip(4)
	var header_colors: PackedColorArray = PackedColorArray()
	for index: int in 16:
		var red: int = reader.u8()
		var green: int = reader.u8()
		var blue: int = reader.u8()
		header_colors.append(Color8(red, green, blue))
	reader.skip(1)
	var planes: int = reader.u8()
	var line_bytes: int = reader.u16()
	var size: Vector2i = high - low + Vector2i.ONE
	if size.x < 1 or size.y < 1 or size.x > MAX_SIDE or size.y > MAX_SIDE or line_bytes < 1:
		return PictureContents.failure(DAMAGED)
	var truecolor: bool = depth == 8 and planes == 3
	var indexed: bool = (depth == 8 and planes == 1) or (depth == 1 and planes <= 4) \
		or ((depth == 2 or depth == 4) and planes == 1)
	if not truecolor and not indexed:
		return PictureContents.failure("This kind of PCX picture is not supported.")

	var line: int = line_bytes * planes
	var needed: int = line * size.y
	var end: int = bytes.size()
	if depth == 8 and planes == 1 and bytes.size() >= HEADER_SIZE + VGA_PALETTE_SIZE \
			and bytes[bytes.size() - VGA_PALETTE_SIZE] == VGA_MARK:
		end = bytes.size() - VGA_PALETTE_SIZE
	var data: PackedByteArray = bytes.slice(HEADER_SIZE, end)
	var rows: PackedByteArray = _unpack(data, needed) if encoded else data
	if rows.size() < needed:
		return PictureContents.failure(DAMAGED)
	if truecolor:
		return PictureContents.of_truecolor(_truecolor(rows, size, line_bytes))

	var indices: PackedByteArray = PackedByteArray()
	indices.resize(size.x * size.y)
	for y: int in size.y:
		var start: int = y * line
		for x: int in size.x:
			var index: int = 0
			if depth == 8:
				index = rows[start + x]
			elif depth == 1:
				for plane: int in planes:
					@warning_ignore("integer_division")
					if rows[start + plane * line_bytes + x / 8] & (0x80 >> x % 8):
						index |= 1 << plane
			else:
				@warning_ignore("integer_division")
				var per_byte: int = 8 / depth
				@warning_ignore("integer_division")
				index = rows[start + x / per_byte] >> (8 - depth * (x % per_byte + 1)) & ((1 << depth) - 1)
			indices[y * size.x + x] = index
	var contents: PictureContents = PictureContents.new()
	var colors: PackedColorArray = PackedColorArray()
	if depth == 8:
		if end == bytes.size():
			contents.warn("The PCX file has no 256-colour palette: greys were used.")
			for index: int in 256:
				colors.append(Color8(index, index, index))
		else:
			var at: int = bytes.size() - VGA_PALETTE_SIZE + 1
			for index: int in 256:
				colors.append(Color8(bytes[at + index * 3], bytes[at + index * 3 + 1], bytes[at + index * 3 + 2]))
	else:
		var count: int = 1 << (depth * planes)
		colors = header_colors.slice(0, count)
		if count == 2 and colors[0] == colors[1]:
			colors = PackedColorArray([Color.BLACK, Color.WHITE])
	# The real palette length, when PixelForge wrote the file.
	if bytes[MARK_AT] == 0x50 and bytes[MARK_AT + 1] == 0x46:
		var length: int = bytes[MARK_AT + 2] | bytes[MARK_AT + 3] << 8
		if length >= 1 and length <= colors.size():
			colors.resize(length)
	var coverage: PackedByteArray = PackedByteArray()
	coverage.resize(indices.size())
	coverage.fill(255)
	contents.frames.append(IndexedPicture.from_bytes(size, indices, coverage, colors))
	contents.frame_count = 1
	return contents


static func write(picture: IndexedPicture) -> PackedByteArray:
	var size: Vector2i = picture.size
	var colors: PackedColorArray = picture.colors
	var length: int = maxi(colors.size(), picture.highest_index() + 1)
	@warning_ignore("integer_division")
	var line_bytes: int = (size.x + 1) / 2 * 2
	var file: ByteWriter = ByteWriter.new()
	file.u8(MANUFACTURER).u8(5).u8(1).u8(8)
	file.u16(0).u16(0).u16(size.x - 1).u16(size.y - 1).u16(72).u16(72)
	for index: int in 16:
		var color: Color = colors[index] if index < colors.size() else Color.BLACK
		file.u8(color.r8).u8(color.g8).u8(color.b8)
	file.u8(0).u8(1).u16(line_bytes).u16(1).u16(0).u16(0)
	file.text("PF").u16(length)
	file.zeros(HEADER_SIZE - file.size())
	var indices: PackedByteArray = picture.indices()
	for y: int in size.y:
		var row: PackedByteArray = indices.slice(y * size.x, (y + 1) * size.x)
		row.resize(line_bytes)
		file.put(pack(row))
	file.u8(VGA_MARK)
	for index: int in 256:
		var color: Color = colors[index] if index < colors.size() else Color.BLACK
		file.u8(color.r8).u8(color.g8).u8(color.b8)
	return file.bytes


## 16 colours in 4 planes of 1 bit, RLE, the colours in the header (version 5).
static func write_planar(picture: IndexedPicture) -> PackedByteArray:
	const PLANES: int = 4
	var size: Vector2i = picture.size
	var colors: PackedColorArray = picture.colors
	@warning_ignore("integer_division")
	var line_bytes: int = (size.x + 15) / 16 * 2
	var file: ByteWriter = ByteWriter.new()
	file.u8(MANUFACTURER).u8(5).u8(1).u8(1)
	file.u16(0).u16(0).u16(size.x - 1).u16(size.y - 1).u16(72).u16(72)
	for index: int in 16:
		var color: Color = colors[index] if index < colors.size() else Color.BLACK
		file.u8(color.r8).u8(color.g8).u8(color.b8)
	file.u8(0).u8(PLANES).u16(line_bytes).u16(1).u16(0).u16(0)
	file.text("PF").u16(mini(maxi(colors.size(), 1), 16))
	file.zeros(HEADER_SIZE - file.size())
	var indices: PackedByteArray = picture.indices()
	for y: int in size.y:
		for plane: int in PLANES:
			var row: PackedByteArray = PackedByteArray()
			row.resize(line_bytes)
			for x: int in size.x:
				if indices[y * size.x + x] & (1 << plane):
					@warning_ignore("integer_division")
					row[x / 8] |= 0x80 >> x % 8
			file.put(pack(row))
	return file.bytes


## PCX RLE for one line: runs of up to 63 as 0xC0 | count and the byte; single
## bytes below 0xC0 as they are.
static func pack(line: PackedByteArray) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	var at: int = 0
	while at < line.size():
		var run: int = 1
		while at + run < line.size() and run < 63 and line[at + run] == line[at]:
			run += 1
		if run == 1 and line[at] < 0xC0:
			result.append(line[at])
		else:
			result.append(0xC0 | run)
			result.append(line[at])
		at += run
	return result


static func _unpack(data: PackedByteArray, needed: int) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	result.resize(needed)
	var written: int = 0
	var at: int = 0
	while written < needed and at < data.size():
		var byte: int = data[at]
		at += 1
		if byte >= 0xC0:
			if at >= data.size():
				break
			var value: int = data[at]
			at += 1
			for step: int in byte & 0x3F:
				if written < needed:
					result[written] = value
					written += 1
		else:
			result[written] = byte
			written += 1
	result.resize(written)
	return result


static func _truecolor(rows: PackedByteArray, size: Vector2i, line_bytes: int) -> Image:
	var rgb: PackedByteArray = PackedByteArray()
	rgb.resize(size.x * size.y * 3)
	for y: int in size.y:
		for plane: int in 3:
			var start: int = (y * 3 + plane) * line_bytes
			for x: int in size.x:
				rgb[(y * size.x + x) * 3 + plane] = rows[start + x]
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGB8, rgb)
