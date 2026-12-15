class_name GifCodec
extends RefCounted
## GIF pictures, still or animated, read and written with their palette order.
##
## Reading composes each frame as a viewer shows it (frame rectangles, the
## transparent index, disposal 1–3, interlacing). All frames end up in one
## palette: the global table, then the colours of local tables it lacks
## (nearest colour once 256 are taken, with a warning). Disposal 2 clears to
## transparent, as browsers do.
##
## Writing: a global table (and a local one for each frame whose colours differ),
## LZW at the smallest code size that holds the table, NETSCAPE looping for
## animations. When no frame has transparent pixels each frame stores only the
## rows that changed; otherwise every frame is whole and cleared after showing.
## A small application block ("PIXFORGE") records the palette's real length,
## since GIF tables come in powers of two.

const MAX_CODES: int = 4096
const APPLICATION: String = "PIXFORGE1.0"
const LOOP_APPLICATION: String = "NETSCAPE2.0"
## Viewers slow down anything shorter (hundredths of a second).
const SHORTEST_DELAY: int = 2

const DAMAGED: String = "The GIF file is damaged."


## The palette all frames share, growing as local tables bring new colours.
class Merge:
	extends RefCounted
	var colors: PackedColorArray

	func _init(start: PackedColorArray) -> void:
		colors = start.duplicate()

	## Where each entry of a frame's table lands in the palette, adding colours it
	## lacks while there is room.
	func map(table: PackedColorArray, contents: PictureContents) -> PackedByteArray:
		var result: PackedByteArray = PackedByteArray()
		result.resize(table.size())
		for index: int in table.size():
			if index < colors.size() and colors[index] == table[index]:
				result[index] = index
				continue
			var found: int = colors.find(table[index])
			if found < 0 and colors.size() < Palette.MAX_SIZE:
				colors.append(table[index])
				found = colors.size() - 1
			elif found < 0:
				found = GifCodec.nearest_rgb(table[index], colors)
				contents.warn("The GIF's frames use more than 256 colours together: some were replaced by the nearest.")
			result[index] = found
		return result


static func is_gif(bytes: PackedByteArray) -> bool:
	var head: String = ByteReader.latin1(bytes.slice(0, 6))
	return head == "GIF87a" or head == "GIF89a"


## The frames of a GIF: the first only, or all of them.
static func read(bytes: PackedByteArray, all_frames: bool = true) -> PictureContents:
	if not is_gif(bytes):
		return PictureContents.failure("This is not a GIF file.")
	var reader: ByteReader = ByteReader.new(bytes)
	reader.skip(6)
	var size: Vector2i = Vector2i(reader.u16(), reader.u16())
	var flags: int = reader.u8()
	reader.skip(2)
	if size.x < 1 or size.y < 1:
		return PictureContents.failure(DAMAGED)
	var global: PackedColorArray = _read_table(reader, flags)

	var contents: PictureContents = PictureContents.new()
	var palette: Merge = Merge.new(global)
	var saved_length: int = -1
	# The screen as indices into `palette`, and which pixels show.
	var screen: PackedByteArray = PackedByteArray()
	screen.resize(size.x * size.y)
	var shown: PackedByteArray = PackedByteArray()
	shown.resize(size.x * size.y)
	var transparent: int = -1
	var disposal: int = 0
	var delay: int = 0
	while reader.remaining() > 0:
		var block: int = reader.u8()
		if block == 0x3B:
			break
		if block == 0x21:
			var label: int = reader.u8()
			var data: PackedByteArray = _sub_blocks(reader)
			if label == 0xF9 and data.size() >= 4:
				disposal = data[0] >> 2 & 7
				delay = data[1] | data[2] << 8
				transparent = data[3] if data[0] & 1 else -1
			elif label == 0xFF and data.size() >= 13 and ByteReader.latin1(data.slice(0, 11)) == APPLICATION:
				saved_length = data[11] | data[12] << 8
			continue
		if block != 0x2C:
			return _ended_early(contents, DAMAGED)
		var rect: Rect2i = Rect2i(reader.u16(), reader.u16(), reader.u16(), reader.u16())
		var frame_flags: int = reader.u8()
		var local: PackedColorArray = _read_table(reader, frame_flags)
		var min_bits: int = reader.u8()
		var packed: PackedByteArray = _sub_blocks(reader)
		if reader.short:
			return _ended_early(contents, DAMAGED)
		contents.frame_count += 1
		if not all_frames and contents.frame_count > 1:
			continue
		var table: PackedColorArray = local if not local.is_empty() else global
		if table.is_empty():
			table = _grey_table(min_bits)
			contents.warn("The GIF has no colours of its own: greys were used.")
		if palette.colors.is_empty():
			palette.colors = table.duplicate()
		var map: PackedByteArray = palette.map(table, contents)
		var pixels: PackedByteArray = lzw_decode(packed, min_bits, rect.size.x * rect.size.y)
		if pixels.size() < rect.size.x * rect.size.y:
			contents.warn("A frame of the GIF is cut short.")
			pixels.resize(rect.size.x * rect.size.y)
		if frame_flags & 0x40:
			pixels = _deinterlaced(pixels, rect.size)
		var before_screen: PackedByteArray = screen.duplicate() if disposal == 3 else PackedByteArray()
		var before_shown: PackedByteArray = shown.duplicate() if disposal == 3 else PackedByteArray()
		var visible: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, size))
		for y: int in range(visible.position.y, visible.end.y):
			for x: int in range(visible.position.x, visible.end.x):
				var index: int = pixels[(y - rect.position.y) * rect.size.x + x - rect.position.x]
				if index == transparent:
					continue
				screen[y * size.x + x] = map[index] if index < map.size() else 0
				shown[y * size.x + x] = 255
		var frame: IndexedPicture = IndexedPicture.from_bytes(size, screen, shown, PackedColorArray())
		frame.delay = delay
		contents.frames.append(frame)
		match disposal:
			2:
				for y: int in range(visible.position.y, visible.end.y):
					for x: int in range(visible.position.x, visible.end.x):
						shown[y * size.x + x] = 0
			3:
				screen = before_screen
				shown = before_shown
		transparent = -1
		disposal = 0
		delay = 0
	if contents.frames.is_empty():
		return PictureContents.failure("The GIF holds no picture.")
	var colors: PackedColorArray = palette.colors
	if saved_length >= 1 and saved_length <= colors.size() and colors.size() == global.size():
		colors.resize(saved_length)
	for frame: IndexedPicture in contents.frames:
		frame.colors = colors
	return contents


## How many frames the GIF holds, without decoding them; 0 when it is no GIF.
static func frame_count(bytes: PackedByteArray) -> int:
	if not is_gif(bytes):
		return 0
	var reader: ByteReader = ByteReader.new(bytes)
	reader.skip(10)
	_read_table(reader, reader.u8())
	reader.skip(2)
	var count: int = 0
	while reader.remaining() > 0 and not reader.short:
		var block: int = reader.u8()
		if block == 0x21:
			reader.skip(1)
			_sub_blocks(reader)
		elif block == 0x2C:
			reader.skip(8)
			_read_table(reader, reader.u8())
			reader.skip(1)
			_sub_blocks(reader)
			count += 1
		else:
			break
	return count


## A still or animated GIF. Each frame's `colors` is its table (`transparent_index`
## may ask for one entry after them), `delay` in hundredths of a second.
static func write(frames: Array[IndexedPicture], loop: bool = true) -> PackedByteArray:
	var first: IndexedPicture = frames[0]
	var size: Vector2i = first.size
	var file: ByteWriter = ByteWriter.new()
	file.text("GIF89a").u16(size.x).u16(size.y)
	var global: PackedColorArray = _table_of(first)
	var global_bits: int = _table_bits(global.size())
	file.u8(0x80 | (global_bits - 1) << 4 | (global_bits - 1)).u8(0).u8(0)
	_write_table(file, global, global_bits)
	_application(file, APPLICATION, PackedByteArray([first.colors.size() & 0xFF, first.colors.size() >> 8]))
	if frames.size() > 1 and loop:
		_application(file, LOOP_APPLICATION, PackedByteArray([1, 0, 0]))
	var whole: bool = false
	for frame: IndexedPicture in frames:
		if frame.transparent_index >= 0:
			whole = true
	var shown: PackedByteArray = PackedByteArray()
	var shown_colors: PackedColorArray = PackedColorArray()
	for frame: IndexedPicture in frames:
		var indices: PackedByteArray = frame.indices()
		var table: PackedColorArray = _table_of(frame)
		var top: int = 0
		var bottom: int = size.y
		if not whole and not shown.is_empty() and table == shown_colors:
			while top < bottom - 1 and _row(indices, size.x, top) == _row(shown, size.x, top):
				top += 1
			while bottom > top + 1 and _row(indices, size.x, bottom - 1) == _row(shown, size.x, bottom - 1):
				bottom -= 1
		# Graphic control: disposal, delay, transparency.
		var disposal: int = 2 if whole else 1
		var has_hole: int = 1 if frame.transparent_index >= 0 else 0
		file.u8(0x21).u8(0xF9).u8(4).u8(disposal << 2 | has_hole)
		file.u16(clampi(frame.delay, 0, 0xFFFF) if frames.size() > 1 else 0)
		file.u8(maxi(frame.transparent_index, 0)).u8(0)
		file.u8(0x2C).u16(0).u16(top).u16(size.x).u16(bottom - top)
		var bits: int = global_bits
		if table == global:
			file.u8(0)
		else:
			bits = _table_bits(table.size())
			file.u8(0x80 | (bits - 1))
			_write_table(file, table, bits)
		var min_bits: int = maxi(2, bits)
		file.u8(min_bits)
		var packed: PackedByteArray = lzw_encode(indices.slice(top * size.x, bottom * size.x), min_bits)
		for at: int in range(0, packed.size(), 255):
			var part: PackedByteArray = packed.slice(at, at + 255)
			file.u8(part.size()).put(part)
		file.u8(0)
		shown = indices
		shown_colors = table
	file.u8(0x3B)
	return file.bytes


## LZW as GIF uses it: codes start at `min_bits` + 1 bits and grow to 12.
static func lzw_encode(pixels: PackedByteArray, min_bits: int) -> PackedByteArray:
	var clear_code: int = 1 << min_bits
	var end_code: int = clear_code + 1
	var result: PackedByteArray = PackedByteArray()
	# The code for each run, by the code for all but its last pixel and that pixel.
	var codes: PackedInt32Array = PackedInt32Array()
	codes.resize(MAX_CODES << min_bits)
	var next: int = end_code + 1
	var width: int = min_bits + 1
	var waiting: int = clear_code
	var waiting_bits: int = width
	if pixels.is_empty():
		waiting |= end_code << waiting_bits
		waiting_bits += width
		while waiting_bits > 0:
			result.append(waiting & 0xFF)
			waiting >>= 8
			waiting_bits -= 8
		return result
	var run: int = pixels[0]
	for index: int in range(1, pixels.size()):
		var pixel: int = pixels[index]
		var place: int = run << min_bits | pixel
		var code: int = codes[place]
		if code != 0:
			run = code
			continue
		waiting |= run << waiting_bits
		waiting_bits += width
		while waiting_bits >= 8:
			result.append(waiting & 0xFF)
			waiting >>= 8
			waiting_bits -= 8
		run = pixel
		if next < MAX_CODES:
			codes[place] = next
			# The reader is one code behind.
			if next == 1 << width:
				width += 1
			next += 1
		else:
			waiting |= clear_code << waiting_bits
			waiting_bits += width
			codes.fill(0)
			next = end_code + 1
			width = min_bits + 1
	waiting |= run << waiting_bits
	waiting_bits += width
	# That code made the reader's table grow once more.
	if next == 1 << width and width < 12:
		width += 1
	waiting |= end_code << waiting_bits
	waiting_bits += width
	while waiting_bits > 0:
		result.append(waiting & 0xFF)
		waiting >>= 8
		waiting_bits -= 8
	return result


## Up to `count` pixels from LZW data; fewer when the data ends first.
static func lzw_decode(data: PackedByteArray, min_bits: int, count: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	if min_bits < 1 or min_bits > 8:
		return out
	out.resize(count)
	var clear_code: int = 1 << min_bits
	var end_code: int = clear_code + 1
	var prefix: PackedInt32Array = PackedInt32Array()
	prefix.resize(MAX_CODES)
	var suffix: PackedByteArray = PackedByteArray()
	suffix.resize(MAX_CODES)
	var first: PackedByteArray = PackedByteArray()
	first.resize(MAX_CODES)
	var lengths: PackedInt32Array = PackedInt32Array()
	lengths.resize(MAX_CODES)
	for code: int in mini(clear_code, 256):
		suffix[code] = code
		first[code] = code
		lengths[code] = 1
	var width: int = min_bits + 1
	var next: int = end_code + 1
	var previous: int = -1
	var written: int = 0
	var buffer: int = 0
	var buffered: int = 0
	var at: int = 0
	while written < count:
		while buffered < width and at < data.size():
			buffer |= data[at] << buffered
			buffered += 8
			at += 1
		if buffered < width:
			break
		var code: int = buffer & ((1 << width) - 1)
		buffer >>= width
		buffered -= width
		if code == clear_code:
			width = min_bits + 1
			next = end_code + 1
			previous = -1
			continue
		if code == end_code:
			break
		if previous < 0:
			if code >= clear_code:
				break
			out[written] = code
			written += 1
			previous = code
			continue
		var start: int = 0
		if code < next and (code < clear_code or code > end_code):
			start = first[code]
		elif code == next:
			start = first[previous]
		else:
			break
		if next < MAX_CODES:
			prefix[next] = previous
			suffix[next] = start
			first[next] = first[previous]
			lengths[next] = lengths[previous] + 1
			next += 1
			if next == 1 << width and width < 12:
				width += 1
		# Write the run backwards from its last pixel.
		var length: int = lengths[code]
		var walk: int = code
		for back: int in range(length - 1, -1, -1):
			if written + back < count:
				out[written + back] = suffix[walk]
			walk = prefix[walk]
		written = mini(written + length, count)
		previous = code
	out.resize(written)
	return out


static func _ended_early(contents: PictureContents, reason: String) -> PictureContents:
	if contents.frames.is_empty():
		return PictureContents.failure(reason)
	contents.warn("The GIF ends early: the frames before the damage were read.")
	return contents


static func _read_table(reader: ByteReader, flags: int) -> PackedColorArray:
	var table: PackedColorArray = PackedColorArray()
	if flags & 0x80 == 0:
		return table
	for index: int in 1 << ((flags & 7) + 1):
		var r: int = reader.u8()
		var g: int = reader.u8()
		var b: int = reader.u8()
		table.append(Color8(r, g, b))
	return table


static func _grey_table(min_bits: int) -> PackedColorArray:
	var count: int = 1 << clampi(min_bits, 1, 8)
	var table: PackedColorArray = PackedColorArray()
	for index: int in count:
		var level: int = roundi(index * 255.0 / maxf(1.0, count - 1))
		table.append(Color8(level, level, level))
	return table


static func nearest_rgb(color: Color, palette: PackedColorArray) -> int:
	var best: int = 0
	var best_distance: int = 0x7FFFFFFF
	for index: int in palette.size():
		var dr: int = color.r8 - palette[index].r8
		var dg: int = color.g8 - palette[index].g8
		var db: int = color.b8 - palette[index].b8
		var distance: int = dr * dr + dg * dg + db * db
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


static func _sub_blocks(reader: ByteReader) -> PackedByteArray:
	var data: PackedByteArray = PackedByteArray()
	while not reader.short:
		var length: int = reader.u8()
		if length == 0:
			break
		data.append_array(reader.take(length))
	return data


## Interlaced rows come every 8th from 0, every 8th from 4, every 4th from 2,
## then every 2nd from 1.
static func _deinterlaced(pixels: PackedByteArray, size: Vector2i) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	result.resize(pixels.size())
	var source_row: int = 0
	for step: Vector2i in [Vector2i(0, 8), Vector2i(4, 8), Vector2i(2, 4), Vector2i(1, 2)]:
		for y: int in range(step.x, size.y, step.y):
			for x: int in size.x:
				result[y * size.x + x] = pixels[source_row * size.x + x]
			source_row += 1
	return result


static func _table_of(frame: IndexedPicture) -> PackedColorArray:
	var table: PackedColorArray = frame.stored_colors()
	var needed: int = maxi(table.size(), frame.highest_index() + 1)
	while table.size() < needed:
		table.append(Color.BLACK)
	return table


## Bits per entry for a table of `count` colours (at least 1, at most 8).
static func _table_bits(count: int) -> int:
	var bits: int = 1
	while 1 << bits < count and bits < 8:
		bits += 1
	return bits


static func _write_table(file: ByteWriter, table: PackedColorArray, bits: int) -> void:
	for index: int in 1 << bits:
		var color: Color = table[index] if index < table.size() else Color.BLACK
		file.u8(color.r8).u8(color.g8).u8(color.b8)


static func _application(file: ByteWriter, identifier: String, data: PackedByteArray) -> void:
	file.u8(0x21).u8(0xFF).u8(11).text(identifier)
	file.u8(data.size()).put(data).u8(0)


static func _row(pixels: PackedByteArray, width: int, row: int) -> PackedByteArray:
	return pixels.slice(row * width, (row + 1) * width)
