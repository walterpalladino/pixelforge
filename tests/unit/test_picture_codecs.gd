extends GdUnitTestSuite
## M5-01 to M5-10: the custom picture codecs.
##
## Readers are checked against files written by other programs: the pictures in
## tests/data/pictures were made with ImageMagick, and each "*.expected*.png"
## is that program's own RGBA reading of the file (for mono.pcx, ffmpeg's: it
## follows the palette stored in the file, as PixelForge does, where ImageMagick
## reads 1-bit PCX inverted). Writers are checked by reading back, by Godot's own
## PNG and BMP loaders, and against the format rules (PNG chunks, CRC, zlib).

const DATA: String = "res://tests/data/pictures/"
const SEED: int = 51


func _colors(count: int) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		colors.append(Color8(index * 37 % 256, 255 - index * 11 % 256, index * 91 % 256))
	return colors


## A picture with every index of the palette used, and transparent pixels on a
## diagonal when `holes`.
func _picture(size: Vector2i, count: int, holes: bool = false) -> IndexedPicture:
	var picture: IndexedPicture = IndexedPicture.create(size, _colors(count))
	for y: int in size.y:
		for x: int in size.x:
			if holes and (x + y) % 5 == 0:
				continue
			IndexImage.put(picture.pixels, x, y, (x * 7 + y * 3) % count, IndexImage.OPAQUE)
	return picture


func _rgba(picture: IndexedPicture) -> Image:
	var out: Image = Image.create_empty(picture.size.x, picture.size.y, false, Image.FORMAT_RGBA8)
	for y: int in picture.size.y:
		for x: int in picture.size.x:
			if IndexImage.get_coverage(picture.pixels, x, y) != 0:
				out.set_pixel(x, y, picture.colors[IndexImage.get_index(picture.pixels, x, y)])
	return out


## Pixels that differ: transparency (alpha under half), or the colour of opaque ones.
func _differences(a: Image, b: Image) -> int:
	if a.get_size() != b.get_size():
		return -1
	var first: Image = a.duplicate() as Image
	var second: Image = b.duplicate() as Image
	first.convert(Image.FORMAT_RGBA8)
	second.convert(Image.FORMAT_RGBA8)
	var bad: int = 0
	for y: int in first.get_height():
		for x: int in first.get_width():
			var p: Color = first.get_pixel(x, y)
			var q: Color = second.get_pixel(x, y)
			if (p.a8 < 128) != (q.a8 < 128) or (q.a8 >= 128 and (p.r8 != q.r8 or p.g8 != q.g8 or p.b8 != q.b8)):
				bad += 1
	return bad


func _expected(name: String) -> Image:
	var image: Image = Image.new()
	image.load_png_from_buffer(FileAccess.get_file_as_bytes(DATA + name))
	return image


func _read(name: String, all_frames: bool = false) -> PictureContents:
	return PictureFile.read(DATA + name, all_frames)


func _same_pictures(a: IndexedPicture, b: IndexedPicture) -> bool:
	return a.size == b.size and a.colors == b.colors and IndexImage.same(a.pixels, b.pixels)


class Chunk:
	extends RefCounted
	var type: String
	var data: PackedByteArray
	var crc: int


func _chunks(png: PackedByteArray) -> Array[Chunk]:
	var found: Array[Chunk] = []
	var reader: ByteReader = ByteReader.new(png, true)
	reader.skip(8)
	while reader.remaining() >= 12:
		var chunk: Chunk = Chunk.new()
		var length: int = reader.u32()
		chunk.type = reader.text(4)
		chunk.data = reader.take(length)
		chunk.crc = reader.u32()
		found.append(chunk)
	return found


func _adler32(data: PackedByteArray) -> int:
	var a: int = 1
	var b: int = 0
	for byte: int in data:
		a = (a + byte) % 65521
		b = (b + a) % 65521
	return b << 16 | a


# Readers against other programs' files --------------------------------------------

func test_indexed_png_files_read_as_other_programs_show_them() -> void:
	for name: String in ["indexed", "indexed_interlaced", "indexed_4bit"]:
		var contents: PictureContents = _read(name + ".png")
		assert_bool(contents.is_ok()).override_failure_message(name + ": " + contents.error).is_true()
		assert_object(contents.truecolor).is_null()
		assert_int(_differences(_rgba(contents.frames[0]), _expected(name + "_png.expected.png"))) \
			.override_failure_message(name).is_equal(0)


func test_png_palette_order_is_the_files() -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(DATA + "indexed.png")
	var plte: PackedByteArray = PackedByteArray()
	for chunk: Chunk in _chunks(bytes):
		if chunk.type == "PLTE":
			plte = chunk.data
	var colors: PackedColorArray = _read("indexed.png").frames[0].colors
	for index: int in colors.size():
		assert_that(colors[index]).is_equal(Color8(plte[index * 3], plte[index * 3 + 1], plte[index * 3 + 2]))


func test_gif_files_read_as_other_programs_show_them() -> void:
	for name: String in ["still", "interlaced"]:
		var contents: PictureContents = _read(name + ".gif")
		assert_bool(contents.is_ok()).is_true()
		assert_int(_differences(_rgba(contents.frames[0]), _expected(name + "_gif.expected.png"))) \
			.override_failure_message(name).is_equal(0)


func test_animated_gif_frames_are_composed_as_viewers_show_them() -> void:
	# Frames 2 and 3 are smaller rectangles, cleared to the background after showing.
	var contents: PictureContents = _read("animated.gif", true)
	assert_int(contents.frame_count).is_equal(3)
	assert_int(contents.frames.size()).is_equal(3)
	for at: int in 3:
		assert_int(_differences(_rgba(contents.frames[at]), _expected("animated_gif.expected_%d.png" % at))) \
			.override_failure_message("frame %d" % at).is_equal(0)
	assert_array([contents.frames[0].delay, contents.frames[1].delay, contents.frames[2].delay]).is_equal([10, 20, 30])
	var first: PictureContents = _read("animated.gif", false)
	assert_int(first.frames.size()).is_equal(1)
	assert_int(first.frame_count).is_equal(3)
	assert_int(PictureFile.frame_count(DATA + "animated.gif")).is_equal(3)


func test_bmp_and_pcx_files_read_as_other_programs_show_them() -> void:
	for file: String in ["palette8.bmp", "palette8_rle.bmp", "palette4.bmp", "palette8.pcx", "mono.pcx"]:
		var contents: PictureContents = _read(file)
		assert_bool(contents.is_ok()).override_failure_message(file + ": " + contents.error).is_true()
		var expected: String = file.get_basename() + "_" + file.get_extension() + ".expected.png"
		assert_int(_differences(_rgba(contents.frames[0]), _expected(expected))).override_failure_message(file).is_equal(0)
	assert_int(_read("palette4.bmp").frames[0].colors.size()).is_equal(16)
	assert_int(_read("mono.pcx").frames[0].colors.size()).is_equal(2)


func test_files_are_recognised_by_their_bytes() -> void:
	var png: PackedByteArray = FileAccess.get_file_as_bytes(DATA + "indexed.png")
	assert_bool(PictureFile.read_bytes(png, "gif").is_ok()).is_true()
	assert_str(PictureFile.read_bytes(PackedByteArray([1, 2, 3, 4, 5]), "xyz").error).is_not_empty()
	assert_int(PictureFile.format_for("a/b.LBM")).is_equal(PictureFile.Format.ILBM)
	assert_int(PictureFile.format_for("a/b.jpg")).is_equal(-1)


# PNG --------------------------------------------------------------------------------

func test_png_written_meets_the_format_rules() -> void:
	var picture: IndexedPicture = _picture(Vector2i(13, 7), 20, true)
	picture.transparent_index = 20
	var png: PackedByteArray = PngCodec.write(picture)
	assert_array(Array(png.slice(0, 8))).is_equal([137, 80, 78, 71, 13, 10, 26, 10])
	var chunks: Array[Chunk] = _chunks(png)
	var types: Array[String] = []
	for chunk: Chunk in chunks:
		types.append(chunk.type)
		assert_int(chunk.crc).is_equal(PngCodec.crc32(chunk.type.to_ascii_buffer() + chunk.data))
	assert_array(types).is_equal(["IHDR", "PLTE", "tRNS", "IDAT", "IEND"])
	var header: ByteReader = ByteReader.new(chunks[0].data, true)
	assert_array([header.u32(), header.u32(), header.u8(), header.u8(), header.u8(), header.u8(), header.u8()]) \
		.is_equal([13, 7, 8, 3, 0, 0, 0])
	assert_int(chunks[1].data.size()).is_equal(21 * 3)
	assert_int(chunks[2].data.size()).is_equal(21)
	assert_int(chunks[2].data[20]).is_equal(0)
	assert_int(chunks[2].data[19]).is_equal(255)
	# The zlib stream: method 8 (deflate), window at most 32 KiB, no preset
	# dictionary, header check, Adler-32 of the rows at the end.
	var stream: PackedByteArray = chunks[3].data
	assert_int(stream[0] & 0x0F).is_equal(8)
	assert_int(stream[0] >> 4).is_less_equal(7)
	assert_int(stream[1] & 0x20).is_equal(0)
	assert_int((stream[0] * 256 + stream[1]) % 31).is_equal(0)
	var rows: PackedByteArray = stream.decompress(7 * 14, FileAccess.COMPRESSION_DEFLATE)
	assert_int(rows.size()).is_equal(7 * 14)
	var tail: ByteReader = ByteReader.new(stream.slice(stream.size() - 4), true)
	assert_int(tail.u32()).is_equal(_adler32(rows))


func test_png_crc_matches_the_standard() -> void:
	assert_int(PngCodec.crc32("IEND".to_ascii_buffer())).is_equal(0xAE426082)
	assert_int(PngCodec.crc32("123456789".to_ascii_buffer())).is_equal(0xCBF43926)


func test_png_round_trips_at_every_bit_depth() -> void:
	for count: int in [2, 4, 9, 16, 17, 256]:
		var picture: IndexedPicture = _picture(Vector2i(11, 5), count)
		var png: PackedByteArray = PngCodec.write(picture)
		var depth: int = _chunks(png)[0].data[8]
		assert_int(depth).is_equal(1 if count <= 2 else 2 if count <= 4 else 4 if count <= 16 else 8)
		var back: PictureContents = PngCodec.read(png)
		assert_bool(_same_pictures(back.frames[0], picture)).override_failure_message("%d colours" % count).is_true()


func test_png_transparency_takes_an_entry_that_reading_drops_again() -> void:
	var picture: IndexedPicture = _picture(Vector2i(9, 9), 20, true)
	picture.transparent_index = picture.colors.size()
	var back: IndexedPicture = PngCodec.read(PngCodec.write(picture)).frames[0]
	assert_int(back.colors.size()).is_equal(20)
	assert_bool(_same_pictures(back, picture)).is_true()


func test_godot_reads_the_written_png_the_same() -> void:
	var picture: IndexedPicture = _picture(Vector2i(10, 6), 30, true)
	picture.transparent_index = 30
	var image: Image = Image.new()
	assert_int(image.load_png_from_buffer(PngCodec.write(picture))).is_equal(OK)
	assert_int(_differences(image, _rgba(picture))).is_equal(0)


func test_png_rows_with_every_filter_are_read() -> void:
	# Build a 4-bit picture whose rows use filters 0 to 4 in turn.
	var size: Vector2i = Vector2i(9, 10)
	var picture: IndexedPicture = _picture(size, 16)
	var row_bytes: int = 5
	var rows: Array[PackedByteArray] = []
	for y: int in size.y:
		var row: PackedByteArray = PackedByteArray()
		row.resize(row_bytes)
		for x: int in size.x:
			@warning_ignore("integer_division")
			row[x / 2] |= IndexImage.get_index(picture.pixels, x, y) << (4 if x % 2 == 0 else 0)
		rows.append(row)
	var raw: PackedByteArray = PackedByteArray()
	for y: int in size.y:
		var filter: int = y % 5
		var above: PackedByteArray = rows[y - 1] if y > 0 else PackedByteArray([0, 0, 0, 0, 0])
		raw.append(filter)
		for x: int in row_bytes:
			var left: int = rows[y][x - 1] if x > 0 else 0
			var corner: int = above[x - 1] if x > 0 else 0
			var predictor: int = 0
			match filter:
				1:
					predictor = left
				2:
					predictor = above[x]
				3:
					predictor = (left + above[x]) >> 1
				4:
					var estimate: int = left + above[x] - corner
					var to_left: int = absi(estimate - left)
					var to_up: int = absi(estimate - above[x])
					var to_corner: int = absi(estimate - corner)
					predictor = left if to_left <= to_up and to_left <= to_corner else above[x] if to_up <= to_corner else corner
			raw.append((rows[y][x] - predictor) & 0xFF)
	var png: PackedByteArray = PngCodec.write(picture)
	var file: ByteWriter = ByteWriter.new(true)
	file.put(png.slice(0, 8))
	for chunk: Chunk in _chunks(png):
		var data: PackedByteArray = chunk.data
		if chunk.type == "IDAT":
			data = raw.compress(FileAccess.COMPRESSION_DEFLATE)
		file.u32(data.size()).text(chunk.type).put(data)
		file.u32(PngCodec.crc32(chunk.type.to_ascii_buffer() + data))
	var back: PictureContents = PngCodec.read(file.bytes)
	assert_bool(back.is_ok()).is_true()
	assert_bool(_same_pictures(back.frames[0], picture)).is_true()


func test_damaged_png_files_are_refused() -> void:
	var png: PackedByteArray = PngCodec.write(_picture(Vector2i(8, 8), 4))
	var broken: PackedByteArray = png.duplicate()
	broken[broken.size() - 20] ^= 0xFF
	assert_str(PngCodec.read(broken).error).is_not_empty()
	assert_str(PngCodec.read(png.slice(0, 40)).error).is_not_empty()
	assert_str(PngCodec.read(PackedByteArray([1, 2, 3])).error).is_not_empty()


func test_truecolour_png_is_handed_back_as_an_image() -> void:
	var image: Image = Image.create_empty(3, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.4, 0.6))
	var contents: PictureContents = PngCodec.read(image.save_png_to_buffer())
	assert_bool(contents.is_ok()).is_true()
	assert_bool(contents.frames.is_empty()).is_true()
	assert_that(contents.truecolor.get_size()).is_equal(Vector2i(3, 2))


# GIF --------------------------------------------------------------------------------

func test_lzw_round_trips_at_every_code_size() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED
	for bits: int in range(2, 9):
		for pattern: int in 2:
			var pixels: PackedByteArray = PackedByteArray()
			# Noise fills the 4096-code table many times; runs fill it slowly.
			for at: int in 20000:
				pixels.append(random.randi_range(0, (1 << bits) - 1) if pattern == 0 else (at >> 6) % (1 << bits))
			var packed: PackedByteArray = GifCodec.lzw_encode(pixels, bits)
			assert_bool(GifCodec.lzw_decode(packed, bits, pixels.size()) == pixels) \
				.override_failure_message("%d bits, pattern %d" % [bits, pattern]).is_true()


func test_gif_round_trips_with_palette_length_and_transparency() -> void:
	var picture: IndexedPicture = _picture(Vector2i(19, 11), 20, true)
	picture.transparent_index = 20
	var frames: Array[IndexedPicture] = [picture]
	var back: PictureContents = GifCodec.read(GifCodec.write(frames))
	assert_int(back.frames.size()).is_equal(1)
	assert_bool(_same_pictures(back.frames[0], picture)).is_true()


func test_gif_animation_round_trips_frame_by_frame() -> void:
	var frames: Array[IndexedPicture] = []
	for at: int in 4:
		var frame: IndexedPicture = _picture(Vector2i(12, 9), 8)
		IndexImage.put(frame.pixels, at, 4, 7, IndexImage.OPAQUE)
		frame.delay = 5 + at
		frames.append(frame)
	var bytes: PackedByteArray = GifCodec.write(frames)
	assert_int(ByteReader.latin1(bytes).find("NETSCAPE2.0")).is_greater(0)
	var back: PictureContents = GifCodec.read(bytes, true)
	assert_int(back.frames.size()).is_equal(4)
	for at: int in 4:
		assert_bool(_same_pictures(back.frames[at], frames[at])).override_failure_message("frame %d" % at).is_true()
		assert_int(back.frames[at].delay).is_equal(5 + at)


func test_gif_frames_turning_transparent_are_cleared() -> void:
	var first: IndexedPicture = _picture(Vector2i(8, 8), 4)
	var second: IndexedPicture = _picture(Vector2i(8, 8), 4, true)
	for frame: IndexedPicture in [first, second]:
		frame.transparent_index = 4
	var frames: Array[IndexedPicture] = [first, second]
	var back: PictureContents = GifCodec.read(GifCodec.write(frames), true)
	assert_bool(_same_pictures(back.frames[1], second)).is_true()


func test_gif_frames_with_their_own_colours_share_one_palette() -> void:
	var first: IndexedPicture = _picture(Vector2i(6, 6), 4)
	var second: IndexedPicture = first.clone()
	second.colors = PackedColorArray([Color8(250, 1, 1), Color8(1, 250, 1), Color8(1, 1, 250), Color8(9, 9, 9)])
	var frames: Array[IndexedPicture] = [first, second]
	var back: PictureContents = GifCodec.read(GifCodec.write(frames), true)
	assert_int(back.frames[1].colors.size()).is_equal(8)
	assert_int(_differences(_rgba(back.frames[0]), _rgba(first))).is_equal(0)
	assert_int(_differences(_rgba(back.frames[1]), _rgba(second))).is_equal(0)


# ILBM -------------------------------------------------------------------------------

func test_byterun1_round_trips() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED + 1
	for round_trip: int in 30:
		var row: PackedByteArray = PackedByteArray()
		for at: int in random.randi_range(1, 300):
			row.append(random.randi_range(0, 3) if random.randf() < 0.7 else 9)
		assert_bool(IlbmCodec.unpack(IlbmCodec.pack(row), row.size()) == row).is_true()
	var flat: PackedByteArray = PackedByteArray()
	flat.resize(40)
	assert_array(Array(IlbmCodec.pack(flat))).is_equal([257 - 40, 0])


func test_ilbm_round_trips_planes_mask_ranges_and_aspect() -> void:
	for count: int in [2, 5, 32, 256]:
		var picture: IndexedPicture = _picture(Vector2i(21, 9), count, count == 32)
		picture.pixel_aspect = 10.0 / 11.0
		picture.ranges = [CycleRange.create(0, count - 1, 10.0), CycleRange.create(0, 1, 2.5, CycleRange.Direction.REVERSE)]
		picture.ranges[1].active = false
		var back: PictureContents = IlbmCodec.read(IlbmCodec.write(picture))
		assert_bool(back.is_ok()).is_true()
		var read: IndexedPicture = back.frames[0]
		assert_bool(_same_pictures(read, picture)).override_failure_message("%d colours" % count).is_true()
		assert_float(read.pixel_aspect).is_equal_approx(10.0 / 11.0, 0.0001)
		assert_int(read.ranges.size()).is_equal(2)
		for at: int in 2:
			assert_bool(read.ranges[at].equals(picture.ranges[at])).override_failure_message("range %d" % at).is_true()


func test_ilbm_written_has_planes_for_the_palette_and_a_mask_only_when_needed() -> void:
	var form: IffForm = IffForm.parse(IlbmCodec.write(_picture(Vector2i(4, 4), 5)))
	var header: PackedByteArray = form.find("BMHD").data
	assert_int(header[8]).is_equal(3)
	assert_int(header[9]).is_equal(0)
	assert_int(header[11] & IlbmCodec.CMAP_OK).is_equal(IlbmCodec.CMAP_OK)
	assert_int(form.find("CMAP").size()).is_equal(15)
	var masked: IffForm = IffForm.parse(IlbmCodec.write(_picture(Vector2i(4, 4), 5, true)))
	assert_int(masked.find("BMHD").data[9]).is_equal(IlbmCodec.MASK_PLANE)


## A "FORM" with a BMHD of these planes, masking, compression and flags, the
## chunks given, and an unpacked body.
func _form(type: String, size: Vector2i, planes: int, masking: int, flags: int, chunks: Dictionary[String, PackedByteArray],
		body: PackedByteArray) -> PackedByteArray:
	var file: ByteWriter = ByteWriter.new(true)
	var header: ByteWriter = ByteWriter.new(true)
	header.u16(size.x).u16(size.y).u16(0).u16(0).u8(planes).u8(masking).u8(0).u8(flags).u16(3).u8(1).u8(1)
	header.u16(size.x).u16(size.y)
	IffForm.add_chunk(file, "BMHD", header.bytes)
	for id: String in chunks:
		IffForm.add_chunk(file, id, chunks[id])
	IffForm.add_chunk(file, "BODY", body)
	return IffForm.form(type, file.bytes)


func test_ilbm_reads_old_four_bit_colour_maps_and_extra_half_brite() -> void:
	# 6 planes, half-brite: every pixel index 33 (bits 0 and 5).
	var body: PackedByteArray = PackedByteArray()
	for plane: int in 6:
		body.append_array([0x80 if plane == 0 or plane == 5 else 0, 0])
	var cmap: PackedByteArray = PackedByteArray()
	for index: int in 32:
		cmap.append_array([0xF0, 0x80, 0x00] if index == 1 else [0, 0, 0])
	var chunks: Dictionary[String, PackedByteArray] = {"CMAP": cmap, "CAMG": PackedByteArray([0, 0, 0, 0x80])}
	var picture: IndexedPicture = IlbmCodec.read(_form("ILBM", Vector2i(1, 1), 6, 0, 0, chunks, body)).frames[0]
	assert_int(picture.colors.size()).is_equal(64)
	assert_that(picture.colors[1]).is_equal(Color8(0xFF, 0x88, 0x00))
	assert_that(picture.colors[33]).is_equal(Color8(0x7F, 0x44, 0x00))
	assert_int(IndexImage.get_index(picture.pixels, 0, 0)).is_equal(33)
	# With the header's 8-bit flag the same map is taken as it is.
	var exact: IndexedPicture = IlbmCodec.read(_form("ILBM", Vector2i(1, 1), 6, 0, IlbmCodec.CMAP_OK, chunks, body)).frames[0]
	assert_that(exact.colors[1]).is_equal(Color8(0xF0, 0x80, 0x00))


func test_ilbm_reads_pbm_transparent_colour_and_ccrt() -> void:
	var cmap: PackedByteArray = PackedByteArray()
	for index: int in 256:
		cmap.append_array([index, index, 255 - index])
	var ccrt: ByteWriter = ByteWriter.new(true)
	ccrt.u16(0xFFFF).u8(10).u8(20).u32(0).u32(250000).u16(0)
	var chunks: Dictionary[String, PackedByteArray] = {"CMAP": cmap, "CCRT": ccrt.bytes}
	# PBM rows are bytes, padded to an even length; masking 2 makes index 3 transparent.
	var picture: IndexedPicture = IlbmCodec.read(_form("PBM ", Vector2i(3, 2), 8, 2, IlbmCodec.CMAP_OK, chunks,
		PackedByteArray([1, 2, 3, 0, 3, 200, 7, 0]))).frames[0]
	assert_int(IndexImage.get_index(picture.pixels, 1, 0)).is_equal(2)
	assert_int(IndexImage.get_index(picture.pixels, 1, 1)).is_equal(200)
	assert_int(IndexImage.get_coverage(picture.pixels, 2, 0)).is_equal(0)
	assert_int(IndexImage.get_coverage(picture.pixels, 0, 1)).is_equal(0)
	assert_int(picture.ranges.size()).is_equal(1)
	var cycle: CycleRange = picture.ranges[0]
	assert_array([cycle.start_index, cycle.end_index, cycle.direction, cycle.active]) \
		.is_equal([10, 20, CycleRange.Direction.REVERSE, true])
	assert_float(cycle.speed).is_equal(4.0)


func test_ilbm_refuses_ham8_and_true_colour() -> void:
	# HAM6 is read since M7-20 (test_amiga_ham); HAM8 (8 planes, AGA) is not.
	var ham: Dictionary[String, PackedByteArray] = {"CAMG": PackedByteArray([0, 0, 0x08, 0])}
	var body: PackedByteArray = PackedByteArray()
	body.resize(16)
	assert_str(IlbmCodec.read(_form("ILBM", Vector2i(1, 1), 8, 0, 0, ham, body)).error).contains("HAM8")
	var none: Dictionary[String, PackedByteArray] = {}
	assert_str(IlbmCodec.read(_form("ILBM", Vector2i(1, 1), 24, 0, 0, none, PackedByteArray())).error).is_not_empty()


func test_ilbm_aspect_is_the_closest_ratio_of_bytes() -> void:
	assert_that(IlbmCodec.aspect_ratio(1.0)).is_equal(Vector2i(1, 1))
	assert_that(IlbmCodec.aspect_ratio(10.0 / 11.0)).is_equal(Vector2i(10, 11))
	assert_that(IlbmCodec.aspect_ratio(2.0)).is_equal(Vector2i(2, 1))


# BMP and PCX ------------------------------------------------------------------------

func test_bmp_round_trips_with_its_palette_length() -> void:
	var picture: IndexedPicture = _picture(Vector2i(13, 6), 20)
	var bytes: PackedByteArray = BmpCodec.write(picture)
	assert_bool(_same_pictures(BmpCodec.read(bytes).frames[0], picture)).is_true()
	var image: Image = Image.new()
	assert_int(image.load_bmp_from_buffer(bytes)).is_equal(OK)
	assert_int(_differences(image, _rgba(picture))).is_equal(0)


func test_bmp_rle_skips_leave_pixels_transparent() -> void:
	var file: ByteWriter = ByteWriter.new()
	var rle: PackedByteArray = PackedByteArray([3, 1, 0, 0,  0, 2, 1, 0, 0, 3, 4, 5, 6, 0,  0, 1])
	file.text("BM").u32(14 + 40 + 8 + rle.size()).u32(0).u32(14 + 40 + 8)
	file.u32(40).u32(4).u32(2).u16(1).u16(8).u32(BmpCodec.RLE8).u32(rle.size()).u32(0).u32(0).u32(2).u32(0)
	file.put(PackedByteArray([0, 0, 255, 0, 255, 0, 0, 0])).put(rle)
	var picture: IndexedPicture = BmpCodec.read(file.bytes).frames[0]
	# Bottom row: three of index 1, then nothing. Top row: one skipped, then 4 5 6.
	var bottom: Array[int] = []
	var top: Array[int] = []
	for x: int in 4:
		bottom.append(IndexImage.get_index(picture.pixels, x, 1) if IndexImage.get_coverage(picture.pixels, x, 1) else -1)
		top.append(IndexImage.get_index(picture.pixels, x, 0) if IndexImage.get_coverage(picture.pixels, x, 0) else -1)
	assert_array(bottom).is_equal([1, 1, 1, -1])
	assert_array(top).is_equal([-1, 4, 5, 6])


func test_pcx_round_trips_with_its_palette_length() -> void:
	for count: int in [2, 20, 256]:
		var picture: IndexedPicture = _picture(Vector2i(15, 4), count)
		assert_bool(_same_pictures(PcxCodec.read(PcxCodec.write(picture)).frames[0], picture)) \
			.override_failure_message("%d colours" % count).is_true()


func test_pcx_runs_keep_high_bytes_and_stop_at_63() -> void:
	var line: PackedByteArray = PackedByteArray([0xC5, 7, 7])
	var run: PackedByteArray = PackedByteArray()
	run.resize(70)
	line.append_array(run)
	assert_array(Array(PcxCodec.pack(line))).is_equal([0xC1, 0xC5, 0xC2, 7, 0xC0 | 63, 0, 0xC0 | 7, 0])


func test_pcx_reads_planar_ega_and_true_colour() -> void:
	# 16 colours in four 1-bit planes; the pixel at x = 0 has index 0b1010.
	var file: ByteWriter = ByteWriter.new()
	file.u8(10).u8(5).u8(1).u8(1).u16(0).u16(0).u16(7).u16(0).u16(72).u16(72)
	for index: int in 16:
		file.u8(index * 16).u8(0).u8(0)
	file.u8(0).u8(4).u16(2).u16(1).u16(0).u16(0)
	file.zeros(PcxCodec.HEADER_SIZE - file.size())
	file.put(PackedByteArray([0, 0, 0x80, 0, 0, 0, 0x80, 0]))
	var picture: IndexedPicture = PcxCodec.read(file.bytes).frames[0]
	assert_int(picture.colors.size()).is_equal(16)
	assert_int(IndexImage.get_index(picture.pixels, 0, 0)).is_equal(10)
	assert_int(IndexImage.get_index(picture.pixels, 1, 0)).is_equal(0)
	var rgb: ByteWriter = ByteWriter.new()
	rgb.u8(10).u8(5).u8(0).u8(8).u16(0).u16(0).u16(0).u16(0).u16(72).u16(72)
	rgb.zeros(48).u8(0).u8(3).u16(2).u16(1).u16(0).u16(0)
	rgb.zeros(PcxCodec.HEADER_SIZE - rgb.size())
	rgb.put(PackedByteArray([200, 0, 100, 0, 50, 0]))
	var contents: PictureContents = PcxCodec.read(rgb.bytes)
	assert_object(contents.truecolor).is_not_null()
	assert_that(contents.truecolor.get_pixel(0, 0)).is_equal(Color8(200, 100, 50))
