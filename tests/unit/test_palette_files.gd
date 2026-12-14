extends GdUnitTestSuite
## Palette file codecs (.pal, .gpl, .hex, .act), the quantizer behind "Palette
## from image", and the session and dialog that use them.

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("palette_files")


func _sample() -> Palette:
	var colors: PackedColorArray = PackedColorArray()
	for at: int in 20:
		colors.append(Color8(at * 12, 255 - at * 7, (at * 37) % 256))
	return Palette.new(colors, "Sample")


func _write_bytes(file_name: String, bytes: PackedByteArray) -> String:
	var path: String = _folder.path_join(file_name)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return path


func _write_text(file_name: String, text: String) -> String:
	return _write_bytes(file_name, text.to_utf8_buffer())


func test_every_format_round_trips() -> void:
	var palette: Palette = _sample()
	for extension: String in PaletteFile.EXTENSIONS:
		var path: String = _folder.path_join("sample_file." + extension)
		assert_str(PaletteFile.write(palette, path)).is_empty()
		var contents: PaletteFile.Contents = PaletteFile.read(path)
		assert_str(contents.error).override_failure_message(extension).is_empty()
		assert_that(contents.colors).override_failure_message(extension).is_equal(palette.get_colors())
		# Only GIMP files carry a name; the others are named after the file.
		assert_str(contents.name).is_equal("Sample" if extension == "gpl" else "sample_file")


func test_a_full_256_colour_palette_round_trips() -> void:
	var palette: Palette = BuiltinPalettes.make(&"vga_mode13h")
	for extension: String in PaletteFile.EXTENSIONS:
		var path: String = _folder.path_join("vga." + extension)
		assert_str(PaletteFile.write(palette, path)).is_empty()
		assert_that(PaletteFile.read(path).colors).is_equal(palette.get_colors())


func test_jasc_text() -> void:
	var text: String = PaletteFile.format_jasc(PackedColorArray([Color.RED, Color8(1, 2, 3)]))
	assert_str(text).is_equal("JASC-PAL\r\n0100\r\n2\r\n255 0 0\r\n1 2 3\r\n")
	assert_that(PaletteFile.parse_jasc("JASC-PAL\n0100\n2\n0 0 0\n255 255 255\n")) \
		.is_equal(PackedColorArray([Color.BLACK, Color.WHITE]))
	assert_bool(PaletteFile.parse_jasc("JASC-PAL\r\n0100\r\n3\r\n0 0 0\r\n1 1 1\r\n").is_empty()).is_true()
	assert_bool(PaletteFile.parse_jasc("JASC-PAL\r\n0100\r\n1\r\n0 0 300\r\n").is_empty()).is_true()
	assert_bool(PaletteFile.parse_jasc("RIFF").is_empty()).is_true()


func test_riff_pal_is_read() -> void:
	var data: PackedByteArray = PackedByteArray([0x00, 0x03, 2, 0, 255, 0, 0, 0, 0, 0, 255, 0])
	var bytes: PackedByteArray = "RIFF".to_ascii_buffer()
	bytes.append_array(PackedByteArray([20 + 4, 0, 0, 0]))
	bytes.append_array("PAL data".to_ascii_buffer())
	bytes.append_array(PackedByteArray([data.size(), 0, 0, 0]))
	bytes.append_array(data)
	var contents: PaletteFile.Contents = PaletteFile.read(_write_bytes("riff.pal", bytes))
	assert_str(contents.error).is_empty()
	assert_that(contents.colors).is_equal(PackedColorArray([Color.RED, Color.BLUE]))


func test_gimp_text() -> void:
	var text: String = "GIMP Palette\nName: Sunset sky\nColumns: 4\n# a comment\n  0   0   0\tBlack\n255\t128 64 Orange-ish\n\n"
	assert_that(PaletteFile.parse_gimp(text)).is_equal(PackedColorArray([Color.BLACK, Color8(255, 128, 64)]))
	assert_str(PaletteFile.gimp_name_of(text)).is_equal("Sunset sky")
	assert_str(PaletteFile.gimp_name_of("GIMP Palette\n0 0 0\n")).is_empty()
	assert_bool(PaletteFile.parse_gimp("GIMP Palette\n0 0 zero\n").is_empty()).is_true()
	assert_bool(PaletteFile.parse_gimp("JASC-PAL\n").is_empty()).is_true()
	assert_str(PaletteFile.format_gimp(PackedColorArray([Color.RED]), "Red")) \
		.is_equal("GIMP Palette\nName: Red\nColumns: 16\n#\n255   0   0\tff0000\n")


func test_act_layout() -> void:
	var bytes: PackedByteArray = PaletteFile.format_act(PackedColorArray([Color.RED, Color.BLUE, Color.WHITE]))
	assert_int(bytes.size()).is_equal(772)
	assert_array(Array(bytes.slice(0, 6))).is_equal([255, 0, 0, 0, 0, 255])
	assert_array(Array(bytes.slice(768))).is_equal([0, 3, 0xFF, 0xFF])
	# Without the tail, or with a zero count, all 256 entries are colours.
	var bare: PackedByteArray = bytes.slice(0, 768)
	assert_int(PaletteFile.parse_act(bare).size()).is_equal(256)
	bytes[769] = 0
	assert_int(PaletteFile.parse_act(bytes).size()).is_equal(256)
	assert_bool(PaletteFile.parse_act(PackedByteArray([1, 2, 3])).is_empty()).is_true()


func test_bad_files_are_refused() -> void:
	assert_str(PaletteFile.read(_write_text("notes.txt", "0 0 0")).error).contains("not a palette file")
	assert_str(PaletteFile.read(_folder.path_join("missing.gpl")).error).contains("could not be read")
	assert_str(PaletteFile.read(_write_text("junk.hex", "hello")).error).contains("can read")
	assert_str(PaletteFile.read(_write_text("one.hex", "ff0000")).error).contains("has 1 colours")
	var many: String = "GIMP Palette\n"
	for at: int in 300:
		many += "%d 0 0\n" % (at % 256)
	var contents: PaletteFile.Contents = PaletteFile.read(_write_text("many.gpl", many))
	assert_str(contents.error).contains("has 300 colours")
	assert_bool(contents.colors.is_empty()).is_true()
	assert_str(PaletteFile.write(_sample(), _folder.path_join("x.png"))).is_not_empty()


## A picture with `count` shades from `from` to `to` in each row, plus a
## transparent column.
func _shades(from: Color, to: Color, count: int) -> Image:
	var picture: Image = Image.create_empty(count + 1, 4, false, Image.FORMAT_RGBA8)
	for x: int in count:
		for y: int in 4:
			picture.set_pixel(x, y, from.lerp(to, float(x) / (count - 1)))
	for y: int in 4:
		picture.set_pixel(count, y, Color(0.5, 0.5, 0.5, 0.2))
	return picture


func test_few_colours_are_kept_exactly_dark_to_light() -> void:
	var picture: Image = Image.create_empty(3, 1, false, Image.FORMAT_RGB8)
	picture.set_pixel(0, 0, Color.WHITE)
	picture.set_pixel(1, 0, Color.BLACK)
	picture.set_pixel(2, 0, Color8(200, 0, 0))
	assert_that(Quantizer.palette_for(picture, 16)).is_equal(PackedColorArray([Color.BLACK, Color8(200, 0, 0), Color.WHITE]))
	assert_int(Quantizer.unique_colors(picture, 2).size()).is_equal(0)
	# Translucent pixels are left out.
	assert_int(Quantizer.unique_colors(_shades(Color.BLACK, Color.WHITE, 8), 256).size()).is_equal(8)


func test_median_cut_finds_the_clusters() -> void:
	var picture: Image = Image.create_empty(200, 2, false, Image.FORMAT_RGBA8)
	for x: int in 200:
		picture.set_pixel(x, 0, Color8(180 + x % 60, 10 + x % 30, 20))
		picture.set_pixel(x, 1, Color8(10, 20 + x % 40, 150 + x % 100))
	var colors: PackedColorArray = Quantizer.palette_for(picture, 2)
	assert_int(colors.size()).is_equal(2)
	var reds: int = 0
	var blues: int = 0
	for color: Color in colors:
		if color.r > 0.6 and color.b < 0.2:
			reds += 1
		if color.b > 0.6 and color.r < 0.2:
			blues += 1
	assert_int(reds).is_equal(1)
	assert_int(blues).is_equal(1)
	var many: PackedColorArray = Quantizer.palette_for(_shades(Color.BLACK, Color(1.0, 0.8, 0.3), 1000), 16)
	assert_int(many.size()).is_equal(16)
	for at: int in range(1, many.size()):
		assert_float(Oklab.from_color(many[at]).x).is_greater(Oklab.from_color(many[at - 1]).x)


func test_session_imports_and_exports_with_undo() -> void:
	var document: Document = Document.create(Vector2i(4, 4), Palette.grayscale(16))
	document.get_layer(0).set_pixel(0, 0, 15)
	var session: EditorSession = EditorSession.new(document)
	var path: String = _folder.path_join("two.gpl")
	assert_str(PaletteFile.write(Palette.new(PackedColorArray([Color.BLACK, Color.RED]), "Two"), path)).is_empty()
	session.set_palette_locked(true)
	assert_str(session.import_palette(path)).is_empty()
	var palette: Palette = document.get_palette()
	assert_str(palette.name).is_equal("Two")
	assert_bool(palette.locked).is_false()
	assert_int(palette.size()).is_equal(2)
	# White (entry 15) moves to the nearer of black and red: red.
	assert_int(document.get_layer(0).get_index(0, 0)).is_equal(Oklab.nearest(Color.WHITE, palette.get_colors()))
	session.undo()
	assert_int(palette.size()).is_equal(16)
	assert_bool(palette.locked).is_true()
	assert_int(document.get_layer(0).get_index(0, 0)).is_equal(15)
	assert_str(session.import_palette(_folder.path_join("none.hex"))).is_not_empty()
	var out: String = _folder.path_join("greys.act")
	assert_str(session.export_palette(out)).is_empty()
	assert_that(PaletteFile.read(out).colors).is_equal(Palette.grayscale(16).get_colors())


func test_session_palette_from_image() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(4, 4), Palette.grayscale(16)))
	assert_str(session.palette_from_image(_shades(Color.BLACK, Color.RED, 50), 8, "Reds")).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_equal(8)
	assert_str(palette.name).is_equal("Reds")
	assert_str(session.undo_stack.undo_label()).is_equal("Palette from Image")
	var empty: Image = Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	assert_str(session.palette_from_image(empty, 8, "None")).contains("no opaque")
	# A single colour is padded to the two-entry minimum.
	var flat: Image = Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	flat.fill(Color.RED)
	assert_str(session.palette_from_image(flat, 8, "Flat")).is_empty()
	assert_int(palette.size()).is_equal(2)


func test_from_image_dialog_previews_and_applies() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(4, 4), Palette.grayscale(4)))
	var dialog: PaletteFromImageDialog = auto_free(PaletteFromImageDialog.new())
	dialog.set_session(session)
	dialog.prepare(_shades(Color.BLACK, Color.BLUE, 40), "Blues")
	assert_int(dialog.get_preview().size()).is_equal(4)
	dialog.set_count(12)
	assert_int(dialog.get_preview().size()).is_equal(12)
	assert_str(dialog.apply()).is_empty()
	assert_that(session.document.get_palette().get_colors()).is_equal(dialog.get_preview())
	assert_str(session.document.get_palette().name).is_equal("Blues")
