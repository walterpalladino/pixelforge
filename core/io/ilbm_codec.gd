class_name IlbmCodec
extends RefCounted
## Deluxe Paint pictures: IFF "ILBM" (bitplanes) and "PBM " (one byte per pixel),
## with their colour cycling ranges. Reader ported from TweenVision and widened
## from 5 to 8 planes.
##
## Reading: 1–8 planes, Extra Half-Brite (64 colours from 32), ByteRun1 or no
## packing, a mask plane or a transparent colour, `CRNG` and `CCRT` ranges.
## Colour maps of old 4-bit files (every low nibble 0) are widened to 8 bits
## unless the header says the map is already 8-bit. HAM and 24-bit pictures are
## refused.
##
## Writing: ILBM with as many planes as the palette needs, ByteRun1, a mask plane
## when pixels are transparent (so no colour is spent on it), the colour map at
## its real length, one `CRNG` per range, and the pixel aspect. WriteOptions
## (M7-18, an Amiga screen mode) fix the planes, the colour map's length and
## depth (4 bits per channel, stored as 0xNN), the `CAMG` display mode and
## whether a mask plane may be written; or (M7-25, PC VGA) a "PBM " picture of one
## byte per pixel, as Deluxe Paint IIe writes for 256-colour screens; or (M7-27,
## Deluxe Paint II on the PC) planar ILBM without `CAMG`, padded to 4 `CRNG`.
## Read ILBMs give their number of planes (IndexedPicture.bitplanes).
## PBM colour maps (Deluxe Paint IIe's) hold the VGA DAC's 6-bit values times 4
## (white is 252): when every byte has its low 2 bits clear and the header does
## not say the map is 8-bit, they are widened back (v × 4 → v × 255 / 63).

const MAX_SIDE: int = 16384
const MAX_PLANES: int = 8
const HEADER_SIZE: int = 20
## BMHD masking.
const MASK_PLANE: int = 1
const TRANSPARENT_COLOR: int = 2
## BMHD compression.
const BYTE_RUN: int = 1
## BMHD flags: the colour map holds 8 bits per channel.
const CMAP_OK: int = 0x80
## CAMG screen modes.
const HAM: int = 0x800
const HAM_PLANES: int = 6
const HALF_BRITE: int = 0x80
## CRNG: 16384 is 60 steps per second.
const RATE_ONE: float = 16384.0
const CRNG_ACTIVE: int = 1
const CRNG_REVERSE: int = 2
const MAX_RANGES: int = 8
## The rate Deluxe Paint gives a range never set (10 steps per second).
const UNUSED_RATE: int = 2730

const CUT_SHORT: String = "The picture is cut short."


## How to write for a machine's screen mode instead of for the palette.
class WriteOptions:
	extends RefCounted
	## Bitplanes to write (1-8); 0 for as many as the colours need.
	var planes: int = 0
	## Colour map entries to write (padded with black); -1 for the palette's.
	var colors: int = -1
	## Store each channel at 4 bits (the value n as 0xnn, which every reader takes
	## as it is), without the header's 8-bit flag.
	var four_bit: bool = false
	## The `CAMG` display mode to write; -1 for none.
	var display_mode: int = -1
	## Whether transparent pixels may have a mask plane; otherwise they are
	## written as their index.
	var mask: bool = true
	## Write "PBM " (one byte per pixel, 8 planes in the header, never a mask)
	## instead of ILBM.
	var chunky: bool = false
	## Write at least this many `CRNG` chunks, the ones past the picture's ranges
	## unused (0 to 0, not active), as Deluxe Paint II always writes 4.
	var cycle_slots: int = 0


static func is_iff(bytes: PackedByteArray) -> bool:
	var type: String = ByteReader.latin1(bytes.slice(8, 12))
	return ByteReader.latin1(bytes.slice(0, 4)) == "FORM" and (type == "ILBM" or type == "PBM ")


static func read(bytes: PackedByteArray) -> PictureContents:
	var form: IffForm = IffForm.parse(bytes)
	if not form.error.is_empty():
		return PictureContents.failure(form.error)
	var chunky: bool = form.type == "PBM "
	var header_chunk: IffForm.Chunk = form.find("BMHD")
	var body: IffForm.Chunk = form.find("BODY")
	if (form.type != "ILBM" and not chunky) or header_chunk == null or body == null \
			or header_chunk.size() < HEADER_SIZE:
		return PictureContents.failure("The file holds no picture.")
	var header: ByteReader = header_chunk.reader()
	var size: Vector2i = Vector2i(header.u16(), header.u16())
	header.skip(4)
	var planes: int = header.u8()
	var masking: int = header.u8()
	var compression: int = header.u8()
	var flags: int = header.u8()
	var transparent_color: int = header.u16()
	var x_aspect: int = header.u8()
	var y_aspect: int = header.u8()
	var mode: int = 0
	var camg: IffForm.Chunk = form.find("CAMG")
	var has_mode: bool = camg != null and camg.size() >= 4
	if has_mode:
		mode = camg.reader().u32()
	if mode & HAM and planes != HAM_PLANES:
		return PictureContents.failure("Only HAM6 pictures are supported (HAM8 needs the AGA chip set).")
	if planes < 1 or planes > MAX_PLANES or (chunky and planes != 8):
		return PictureContents.failure("Only pictures of 2 to 256 colours are supported.")
	if size.x < 1 or size.y < 1 or size.x > MAX_SIDE or size.y > MAX_SIDE:
		return PictureContents.failure("The picture's size is not supported.")
	if compression > BYTE_RUN:
		return PictureContents.failure("The picture is packed in an unknown way.")

	var has_mask: bool = masking == MASK_PLANE and not chunky
	var row_size: int = _row_size(size.x, chunky)
	var stored: int = 1 if chunky else planes + (1 if has_mask else 0)
	var needed: int = row_size * stored * size.y
	var rows: PackedByteArray = unpack(body.data, needed) if compression == BYTE_RUN else body.data
	if rows.size() < needed:
		return PictureContents.failure(CUT_SHORT)

	var indices: PackedByteArray = PackedByteArray()
	var coverage: PackedByteArray = PackedByteArray()
	indices.resize(size.x * size.y)
	coverage.resize(size.x * size.y)
	coverage.fill(255)
	if chunky:
		for y: int in size.y:
			for x: int in size.x:
				indices[y * size.x + x] = rows[y * row_size + x]
	else:
		_join_planes(rows, size, row_size, planes, stored, indices)
		if has_mask:
			for y: int in size.y:
				var start: int = (y * stored + planes) * row_size
				for x: int in size.x:
					@warning_ignore("integer_division")
					if rows[start + x / 8] & (0x80 >> x % 8) == 0:
						coverage[y * size.x + x] = 0
	if masking == TRANSPARENT_COLOR:
		for at: int in indices.size():
			if indices[at] == transparent_color:
				coverage[at] = 0

	var contents: PictureContents = PictureContents.new()
	var colors: PackedColorArray = _read_colors(form.find("CMAP"), flags & CMAP_OK != 0, chunky)
	if mode & HAM:
		colors = _decode_ham(size, indices, coverage, colors, contents)
		if contents.truecolor != null:
			contents.frame_count = 1
			return contents
	if mode & HALF_BRITE and planes == 6:
		colors.resize(32)
		for index: int in 32:
			var bright: Color = colors[index] if index < colors.size() else Color.BLACK
			colors.append(Color8(bright.r8 >> 1, bright.g8 >> 1, bright.b8 >> 1))
	if colors.is_empty():
		colors = _greys(1 << planes)
		contents.warn("The picture names no colours: greys were used.")
	var picture: IndexedPicture = IndexedPicture.from_bytes(size, indices, coverage, colors)
	if x_aspect > 0 and y_aspect > 0:
		picture.pixel_aspect = float(x_aspect) / y_aspect
	picture.ranges = _read_ranges(form, contents)
	if has_mode:
		picture.display_mode = mode
	picture.chunky = chunky
	if not chunky:
		picture.bitplanes = planes
	contents.frames.append(picture)
	contents.frame_count = 1
	return contents


static func write(picture: IndexedPicture, options: WriteOptions = null) -> PackedByteArray:
	if options == null:
		options = WriteOptions.new()
	var size: Vector2i = picture.size
	var count: int = maxi(picture.colors.size(), picture.highest_index() + 1)
	var planes: int = 1
	while 1 << planes < count:
		planes += 1
	if options.planes > 0:
		planes = options.planes
	if options.chunky:
		planes = 8
	var has_mask: bool = options.mask and picture.has_transparency() and not options.chunky
	var aspect: Vector2i = aspect_ratio(picture.pixel_aspect)
	var body: ByteWriter = ByteWriter.new(true)

	var header: ByteWriter = ByteWriter.new(true)
	header.u16(size.x).u16(size.y).u16(0).u16(0)
	header.u8(planes).u8(MASK_PLANE if has_mask else 0).u8(BYTE_RUN).u8(0 if options.four_bit else CMAP_OK)
	header.u16(0).u8(aspect.x).u8(aspect.y).u16(size.x).u16(size.y)
	IffForm.add_chunk(body, "BMHD", header.bytes)
	var cmap: PackedByteArray = PackedByteArray()
	var entries: int = picture.colors.size() if options.colors < 0 else options.colors
	for index: int in entries:
		var color: Color = picture.colors[index] if index < picture.colors.size() else Color.BLACK
		if options.four_bit:
			cmap.append_array([roundi(color.r * 15.0) * 17, roundi(color.g * 15.0) * 17, roundi(color.b * 15.0) * 17])
		else:
			cmap.append_array([color.r8, color.g8, color.b8])
	IffForm.add_chunk(body, "CMAP", cmap)
	if options.display_mode >= 0:
		var camg: ByteWriter = ByteWriter.new(true)
		camg.u32(options.display_mode)
		IffForm.add_chunk(body, "CAMG", camg.bytes)
	for cycle: CycleRange in picture.ranges.slice(0, MAX_RANGES):
		var crng: ByteWriter = ByteWriter.new(true)
		var flags: int = (CRNG_ACTIVE if cycle.active else 0) \
			| (CRNG_REVERSE if cycle.direction == CycleRange.Direction.REVERSE else 0)
		crng.u16(0).u16(clampi(roundi(cycle.speed * RATE_ONE / 60.0), 1, int(RATE_ONE))).u16(flags)
		crng.u8(cycle.start_index).u8(cycle.end_index)
		IffForm.add_chunk(body, "CRNG", crng.bytes)
	for _slot: int in range(mini(picture.ranges.size(), MAX_RANGES), options.cycle_slots):
		var unused: ByteWriter = ByteWriter.new(true)
		unused.u16(0).u16(UNUSED_RATE).u16(0).u8(0).u8(0)
		IffForm.add_chunk(body, "CRNG", unused.bytes)

	var data: PackedByteArray = picture.pixels.get_data()
	var row_size: int = _row_size(size.x, options.chunky)
	var packed: PackedByteArray = PackedByteArray()
	if options.chunky:
		var indices: PackedByteArray = picture.indices()
		for y: int in size.y:
			var line: PackedByteArray = indices.slice(y * size.x, (y + 1) * size.x)
			line.resize(row_size)
			packed.append_array(pack(line))
		IffForm.add_chunk(body, "BODY", packed)
		return IffForm.form("PBM ", body.bytes)
	for y: int in size.y:
		for plane: int in planes + (1 if has_mask else 0):
			var row: PackedByteArray = PackedByteArray()
			row.resize(row_size)
			for x: int in size.x:
				var at: int = (y * size.x + x) * 2
				var opaque: bool = data[at + 1] != 0
				var bit: bool = opaque if plane == planes else (opaque and data[at] & (1 << plane) != 0)
				if bit:
					@warning_ignore("integer_division")
					row[x / 8] |= 0x80 >> x % 8
			packed.append_array(pack(row))
	IffForm.add_chunk(body, "BODY", packed)
	return IffForm.form("ILBM", body.bytes)


## ByteRun1: a count byte n, then n + 1 bytes to copy (n < 128) or one byte to
## repeat 257 − n times (n > 128).
static func pack(row: PackedByteArray) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	var at: int = 0
	var size: int = row.size()
	while at < size:
		var run: int = 1
		while at + run < size and run < 128 and row[at + run] == row[at]:
			run += 1
		if run >= 3 or (run == 2 and at + run == size):
			result.append(257 - run)
			result.append(row[at])
			at += run
			continue
		# Copy bytes until a run of three begins.
		var start: int = at
		var copied: int = 0
		while at < size and copied < 128:
			if at + 2 < size and row[at] == row[at + 1] and row[at] == row[at + 2]:
				break
			at += 1
			copied += 1
		result.append(copied - 1)
		result.append_array(row.slice(start, at))
	return result


## Undoes ByteRun1 until `needed` bytes are out (or the data ends).
static func unpack(data: PackedByteArray, needed: int) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	var at: int = 0
	while at < data.size() and result.size() < needed:
		var count: int = data[at]
		at += 1
		if count < 128:
			result.append_array(data.slice(at, at + count + 1))
			at += count + 1
		elif count > 128 and at < data.size():
			var run: PackedByteArray = PackedByteArray()
			run.resize(257 - count)
			run.fill(data[at])
			result.append_array(run)
			at += 1
	return result


## xAspect : yAspect for a pixel aspect, each 1–255.
static func aspect_ratio(pixel_aspect: float) -> Vector2i:
	var best: Vector2i = Vector2i(1, 1)
	var best_error: float = INF
	for height: int in range(1, 256):
		var width: int = roundi(pixel_aspect * height)
		if width < 1 or width > 255:
			continue
		var error: float = absf(float(width) / height - pixel_aspect)
		if error < best_error - 0.0000001:
			best_error = error
			best = Vector2i(width, height)
	return best


## Rows of planes take a whole number of 16-bit words; PBM rows an even count.
@warning_ignore("integer_division")
static func _row_size(width: int, chunky: bool) -> int:
	return (width + 1) / 2 * 2 if chunky else (width + 15) / 16 * 2


## Each plane holds one bit of every pixel's index.
static func _join_planes(rows: PackedByteArray, size: Vector2i, row_size: int, planes: int, stored: int,
		indices: PackedByteArray) -> void:
	for y: int in size.y:
		for plane: int in planes:
			var start: int = (y * stored + plane) * row_size
			var bit: int = 1 << plane
			for x: int in size.x:
				@warning_ignore("integer_division")
				if rows[start + x / 8] & (0x80 >> x % 8):
					indices[y * size.x + x] |= bit


static func _read_colors(chunk: IffForm.Chunk, eight_bit: bool, chunky: bool = false) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	if chunk == null:
		return colors
	@warning_ignore("integer_division")
	var count: int = mini(chunk.size() / 3, Palette.MAX_SIZE)
	var data: PackedByteArray = chunk.data.slice(0, count * 3)
	# Amiga 4-bit maps (0xN0) for ILBM; VGA 6-bit maps (v × 4) for PBM.
	var low_bits: int = 0x03 if chunky else 0x0F
	var narrow: bool = not eight_bit and count > 0
	for byte: int in data:
		if byte & low_bits != 0:
			narrow = false
			break
	for index: int in count:
		var channels: PackedByteArray = data.slice(index * 3, index * 3 + 3)
		if narrow:
			for at: int in 3:
				channels[at] = roundi((channels[at] >> 2) * 255.0 / 63.0) if chunky else (channels[at] >> 4) * 17
		colors.append(Color8(channels[0], channels[1], channels[2]))
	return colors


static func _read_ranges(form: IffForm, contents: PictureContents) -> Array[CycleRange]:
	var ranges: Array[CycleRange] = []
	for chunk: IffForm.Chunk in form.chunks:
		if chunk.id != "CRNG" and chunk.id != "CCRT":
			continue
		var reader: ByteReader = chunk.reader()
		var low: int = 0
		var high: int = 0
		var speed: float = 0.0
		var active: bool = false
		var reverse: bool = false
		if chunk.id == "CRNG" and chunk.size() >= 8:
			reader.skip(2)
			var rate: int = reader.i16()
			var flags: int = reader.i16()
			low = reader.u8()
			high = reader.u8()
			speed = rate * 60.0 / RATE_ONE
			active = flags & CRNG_ACTIVE != 0 and rate > 0
			reverse = flags & CRNG_REVERSE != 0
		elif chunk.id == "CCRT" and chunk.size() >= 14:
			var direction: int = reader.i16()
			low = reader.u8()
			high = reader.u8()
			var seconds: float = reader.i32() + reader.i32() / 1000000.0
			speed = 1.0 / seconds if seconds > 0.0 else 0.0
			active = direction != 0 and seconds > 0.0
			reverse = direction < 0
		if high <= low:
			continue
		if ranges.size() == MAX_RANGES:
			contents.warn("The picture has more than %d cycle ranges: the first %d were kept." % [MAX_RANGES, MAX_RANGES])
			break
		var cycle: CycleRange = CycleRange.create(low, high, snappedf(maxf(speed, CycleRange.MIN_SPEED), 0.01),
			CycleRange.Direction.REVERSE if reverse else CycleRange.Direction.FORWARD)
		cycle.active = active
		ranges.append(cycle)
	return ranges


## HAM6 (M7-20): turns the codes in `indices` into the colours they show, from
## the 16 base colours `colors` (each row starting from the first). When they are
## 256 colours or fewer, `indices` becomes indices into the returned palette (the
## 16 base colours first, then the others as met); otherwise `contents` gets the
## picture in full colour (truecolor) and a warning, and the palette is empty.
static func _decode_ham(size: Vector2i, indices: PackedByteArray, coverage: PackedByteArray,
		colors: PackedColorArray, contents: PictureContents) -> PackedColorArray:
	var bases: PackedInt32Array = PackedInt32Array()
	var palette: PackedColorArray = PackedColorArray()
	var index_of: Dictionary[int, int] = {}
	for base: int in 16:
		var color: Color = colors[base] if base < colors.size() else Color.BLACK
		var key: int = roundi(color.r * 15.0) << 8 | roundi(color.g * 15.0) << 4 | roundi(color.b * 15.0)
		bases.append(key)
		palette.append(_key_color(key))
		if not index_of.has(key):
			index_of[key] = base
	var shown: PackedInt32Array = PackedInt32Array()
	shown.resize(size.x * size.y)
	for y: int in size.y:
		var current: int = bases[0]
		for x: int in size.x:
			var code: int = indices[y * size.x + x]
			var value: int = code & 15
			match code >> 4:
				0:
					current = bases[value]
				1:
					current = (current & 0xFF0) | value
				2:
					current = (current & 0x0FF) | value << 8
				_:
					current = (current & 0xF0F) | value << 4
			shown[y * size.x + x] = current
			if code >= 16 and not index_of.has(current) and palette.size() <= Palette.MAX_SIZE:
				index_of[current] = palette.size()
				palette.append(_key_color(current))
	if palette.size() <= Palette.MAX_SIZE:
		for at: int in shown.size():
			var code: int = indices[at]
			indices[at] = code if code < 16 else index_of[shown[at]]
		return palette
	var rgba: PackedByteArray = PackedByteArray()
	rgba.resize(size.x * size.y * 4)
	for at: int in shown.size():
		var color: Color = _key_color(shown[at])
		rgba[at * 4] = color.r8
		rgba[at * 4 + 1] = color.g8
		rgba[at * 4 + 2] = color.b8
		rgba[at * 4 + 3] = coverage[at]
	contents.truecolor = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, rgba)
	contents.warn("The HAM picture shows more than 256 colours: it is reduced to 256, so it no longer keeps to HAM.")
	return PackedColorArray()


static func _key_color(key: int) -> Color:
	return Color8((key >> 8 & 15) * 17, (key >> 4 & 15) * 17, (key & 15) * 17)


static func _greys(count: int) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		var level: int = roundi(index * 255.0 / maxf(1.0, count - 1))
		colors.append(Color8(level, level, level))
	return colors
