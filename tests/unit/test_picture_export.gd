extends GdUnitTestSuite
## M5-01 to M5-11 seen from the document: exports (PictureExport), imports
## (PictureImport), the session and the File menu. Every indexed format is taken
## through export and import again, and must give back the same pixels and
## palette (the M5-G check, format by format).

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("pictures")


func _colors(count: int) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		colors.append(Color8(index * 41 % 256, 200 - index * 7 % 200, index * 13 % 256))
	return colors


## A 21 × 13 document of `count` colours: the bottom layer full but for a few
## transparent pixels (when `holes`), and a small upper layer.
func _document(count: int = 20, holes: bool = true) -> Document:
	var document: Document = Document.create(Vector2i(21, 13), Palette.new(_colors(count), "Test"))
	var bottom: Layer = document.get_layer(0)
	for y: int in 13:
		for x: int in 21:
			if not (holes and (x * y) % 11 == 3):
				bottom.set_pixel(x, y, (x + 2 * y) % count)
	var top: Layer = document.new_layer("Top")
	top.set_pixel(3, 4, count - 1)
	top.set_pixel(4, 4, 1)
	document.add_layer(top)
	return document


func _path(file: String) -> String:
	return _folder + "/" + file


## The document's stacked pixels, as indices with coverage.
func _flat(document: Document) -> Image:
	return FrameCompositor.indexed_at(document, 0.0, false)


func _flat_filled(document: Document, fill: int) -> Image:
	var flat: Image = _flat(document)
	for y: int in flat.get_height():
		for x: int in flat.get_width():
			if IndexImage.get_coverage(flat, x, y) == 0:
				IndexImage.put(flat, x, y, fill, IndexImage.OPAQUE)
	return flat


# Round trips through every indexed format ------------------------------------------

func test_every_indexed_format_round_trips_pixels_and_palette() -> void:
	for extension: String in ["png", "gif", "iff", "bmp", "pcx"]:
		var document: Document = _document(20, true)
		var path: String = _path("round." + extension)
		var outcome: PictureExport.Outcome = PictureExport.write_picture(document, path, 0.0, 2)
		assert_str(outcome.error).is_empty()
		var back: PictureImport.Outcome = PictureImport.read(path)
		assert_str(back.error).override_failure_message(extension).is_empty()
		var imported: Document = back.document
		assert_that(imported.get_palette().get_colors()).override_failure_message(extension) \
			.is_equal(document.get_palette().get_colors())
		var keeps: bool = extension in ["png", "gif", "iff"]
		var expected: Image = _flat(document) if keeps else _flat_filled(document, 2)
		assert_bool(IndexImage.same(imported.get_layer(0).get_image(), expected)).override_failure_message(extension).is_true()
		assert_int(outcome.warnings.size()).override_failure_message(extension).is_equal(0 if keeps else 1)


func test_full_palettes_round_trip_too() -> void:
	for extension: String in ["png", "gif", "iff", "bmp", "pcx"]:
		var document: Document = _document(256, false)
		var path: String = _path("full." + extension)
		assert_str(PictureExport.write_picture(document, path, 0.0, 0).error).is_empty()
		var imported: Document = PictureImport.read(path).document
		assert_int(imported.get_palette().size()).override_failure_message(extension).is_equal(256)
		assert_bool(IndexImage.same(imported.get_layer(0).get_image(), _flat(document))) \
			.override_failure_message(extension).is_true()


func test_full_palette_with_transparency_fills_and_warns() -> void:
	var document: Document = _document(256, true)
	document.background_index = 9
	var outcome: PictureExport.Outcome = PictureExport.write_picture(document, _path("full.png"), 0.0, 9)
	assert_str(outcome.warnings[0]).contains("index 9")
	var imported: Document = PictureImport.read(_path("full.png")).document
	assert_bool(IndexImage.same(imported.get_layer(0).get_image(), _flat_filled(document, 9))).is_true()


func test_exports_show_what_the_canvas_shows() -> void:
	var document: Document = _document(16, false)
	var reference: Layer = document.new_layer("Ref", Layer.Kind.REFERENCE)
	document.add_layer(reference)
	document.get_layer(1).visible = false
	document.cycle_ranges.add(CycleRange.create(0, 15, 10.0))
	document.get_layer(0).use_document_ranges = true
	# A tenth of a second in: one step of cycling.
	var picture: IndexedPicture = PictureExport.frame_at(document, 0.1)
	assert_bool(IndexImage.same(picture.pixels, FrameCompositor.indexed_at(document, 0.1))).is_true()
	assert_int(IndexImage.get_index(picture.pixels, 3, 4)).is_not_equal(15)
	assert_int(picture.colors.size()).is_equal(16)
	assert_str(PictureExport.write_rgba_png(document, _path("rgba.png"), 0.1).error).is_empty()
	var image: Image = Image.load_from_file(_path("rgba.png"))
	assert_that(image.get_data()).is_equal(FrameCompositor.rgba_at(document, 0.1).get_data())


func test_unknown_extensions_are_refused() -> void:
	assert_str(PictureExport.write_picture(_document(), _path("a.jpg"), 0.0, 0).error).is_not_empty()


# ILBM cycling ---------------------------------------------------------------------

func test_ilbm_keeps_document_ranges_over_the_uncycled_picture() -> void:
	var document: Document = _document(20, false)
	for layer: Layer in document.get_layers():
		layer.use_document_ranges = true
	document.cycle_ranges.add(CycleRange.create(2, 9, 10.0))
	document.cycle_ranges.add(CycleRange.create(10, 14, 4.0, CycleRange.Direction.REVERSE))
	document.pixel_aspect = 10.0 / 11.0
	assert_bool(PictureExport.ilbm_cycling(document).problems.is_empty()).is_true()
	assert_str(PictureExport.write_picture(document, _path("c.lbm"), 0.35, 0).error).is_empty()
	var imported: Document = PictureImport.read(_path("c.lbm")).document
	assert_bool(imported.cycle_ranges.equals(document.cycle_ranges)).is_true()
	assert_bool(IndexImage.same(imported.get_layer(0).get_image(), _flat(document))).is_true()
	assert_bool(imported.get_layer(0).use_document_ranges).is_true()
	assert_float(imported.pixel_aspect).is_equal_approx(10.0 / 11.0, 0.0001)


func test_ilbm_tells_when_layers_cycle_differently() -> void:
	var document: Document = _document()
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 3, 5.0))
	var problems: PackedStringArray = PictureExport.ilbm_cycling(document).problems
	assert_int(problems.size()).is_equal(1)
	var same: Document = _document()
	for layer: Layer in same.get_layers():
		layer.cycle_ranges.add(CycleRange.create(0, 3, 5.0))
	assert_bool(PictureExport.ilbm_cycling(same).problems.is_empty()).is_true()
	assert_int(PictureExport.ilbm_cycling(same).ranges.size()).is_equal(1)
	var pong: Document = _document()
	pong.cycle_ranges.add(CycleRange.create(0, 3, 5.0, CycleRange.Direction.PING_PONG))
	for layer: Layer in pong.get_layers():
		layer.use_document_ranges = true
	assert_str(PictureExport.ilbm_cycling(pong).problems[0]).contains("Ping-pong")


func test_ilbm_without_cycling_holds_the_picture_at_t() -> void:
	var document: Document = _document(20, false)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 19, 10.0))
	assert_str(PictureExport.write_picture(document, _path("still.iff"), 0.25, 0, false).error).is_empty()
	var imported: Document = PictureImport.read(_path("still.iff")).document
	assert_int(imported.cycle_ranges.count()).is_equal(0)
	assert_bool(IndexImage.same(imported.get_layer(0).get_image(), FrameCompositor.indexed_at(document, 0.25))).is_true()


# Animation ------------------------------------------------------------------------

func test_animated_gif_has_one_frame_per_change_with_its_time() -> void:
	var document: Document = _document(20, true)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 3, 10.0))
	var outcome: PictureExport.Outcome = PictureExport.write_animated_gif(document, _path("anim.gif"), 0)
	assert_str(outcome.error).is_empty()
	var contents: PictureContents = PictureFile.read(_path("anim.gif"), true)
	assert_int(contents.frames.size()).is_equal(4)
	for at: int in 4:
		assert_int(contents.frames[at].delay).is_equal(10)
		assert_bool(IndexImage.same(contents.frames[at].pixels, FrameCompositor.indexed_at(document, at / 10.0))) \
			.override_failure_message("frame %d" % at).is_true()


func test_animated_gif_without_cycling_is_one_frame() -> void:
	assert_str(PictureExport.write_animated_gif(_document(), _path("one.gif"), 0).error).is_empty()
	assert_int(PictureFile.frame_count(_path("one.gif"))).is_equal(1)


func test_animated_gif_drops_changes_too_short_for_gif() -> void:
	# 60 steps a second change every frame; GIF shows at most 50 pictures a second.
	var document: Document = _document(20, false)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 5, 60.0))
	assert_str(PictureExport.write_animated_gif(document, _path("fast.gif"), 0).error).is_empty()
	var contents: PictureContents = PictureFile.read(_path("fast.gif"), true)
	var total: int = 0
	for frame: IndexedPicture in contents.frames:
		assert_int(frame.delay).is_greater_equal(PictureExport.SHORTEST_DELAY)
		total += frame.delay
	assert_int(total).is_equal(10)


func test_sprite_sheet_strip_and_grid_with_their_json() -> void:
	var document: Document = _document(20, false)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 4, 10.0))
	assert_str(PictureExport.write_sprite_sheet(document, _path("strip.png"), false).error).is_empty()
	var strip: Image = Image.load_from_file(_path("strip.png"))
	assert_that(strip.get_size()).is_equal(Vector2i(21 * 5, 13))
	var third: Image = strip.get_region(Rect2i(42, 0, 21, 13))
	assert_that(third.get_data()).is_equal(FrameCompositor.rgba_at(document, 0.2).get_data())
	var json: JsonReader = JsonReader.parse(FileAccess.get_file_as_string(_path("strip.json")))
	assert_int(json.get_int("columns", 0, 100)).is_equal(5)
	assert_int(json.get_int("loop_ms", 0, 100000)).is_equal(500)
	var frames: Array[JsonReader] = json.children("frames", 100)
	assert_int(frames.size()).is_equal(5)
	assert_int(frames[2].get_int("x", 0, 1000)).is_equal(42)
	assert_int(frames[2].get_int("duration_ms", 0, 1000)).is_equal(100)
	assert_str(json.get_string("image")).is_equal("strip.png")
	assert_bool(json.has_errors()).is_false()
	assert_str(PictureExport.write_sprite_sheet(document, _path("grid.png"), true).error).is_empty()
	var grid: Image = Image.load_from_file(_path("grid.png"))
	# Five frames about as wide as high: 2 columns, 3 rows.
	assert_that(grid.get_size()).is_equal(Vector2i(21 * 2, 13 * 3))


func test_sprite_strips_wider_than_graphics_cards_take_are_refused() -> void:
	# 17 different frames of 1024 pixels pass 16384.
	var document: Document = Document.create(Vector2i(1024, 8), Palette.grayscale(32))
	for x: int in 17:
		document.get_layer(0).set_pixel(x, 0, x)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 16, 10.0))
	assert_str(PictureExport.write_sprite_sheet(document, _path("wide.png"), false).error).contains("grid")
	assert_str(PictureExport.write_sprite_sheet(document, _path("tall.png"), true).error).is_empty()
	assert_that(Image.load_from_file(_path("tall.png")).get_size()).is_equal(Vector2i(1024, 8 * 17))


func test_layers_export_one_png_each_hidden_ones_too() -> void:
	var document: Document = _document(20, false)
	document.get_layer(1).visible = false
	document.add_layer(document.new_layer("Ref", Layer.Kind.REFERENCE))
	var outcome: PictureExport.Outcome = PictureExport.write_layer_pngs(document, _path("art.png"), 0.0)
	assert_str(outcome.error).is_empty()
	assert_array(Array(outcome.files)).is_equal([_path("art_01_Background.png"), _path("art_02_Top.png")])
	var top: Image = Image.load_from_file(_path("art_02_Top.png"))
	assert_that(top.get_pixel(3, 4)).is_equal(_colors(20)[19])
	assert_float(top.get_pixel(0, 0).a).is_equal(0.0)


# Import ---------------------------------------------------------------------------

func test_truecolour_pictures_keep_their_colours_when_256_are_enough() -> void:
	var image: Image = Image.create_empty(10, 10, false, Image.FORMAT_RGBA8)
	for y: int in 10:
		for x: int in 10:
			image.set_pixel(x, y, Color8(x * 20, y * 20, 100) if x != y else Color(0, 0, 0, 0))
	var outcome: PictureImport.Outcome = PictureImport.from_contents(PictureContents.of_truecolor(image), "Pic")
	assert_bool(outcome.warnings.is_empty()).is_true()
	var document: Document = outcome.document
	var layer: Layer = document.get_layer(0)
	for y: int in 10:
		for x: int in 10:
			if x == y:
				assert_bool(layer.is_opaque(x, y)).is_false()
			else:
				assert_that(document.get_palette().get_color(layer.get_index(x, y))).is_equal(image.get_pixel(x, y))


func test_truecolour_pictures_with_many_colours_are_reduced() -> void:
	var image: Image = Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	for y: int in 32:
		for x: int in 32:
			image.set_pixel(x, y, Color8(x * 8, y * 8, (x + y) * 4))
	var outcome: PictureImport.Outcome = PictureImport.from_contents(PictureContents.of_truecolor(image), "Many")
	assert_str(outcome.warnings[0]).contains("256")
	assert_int(outcome.document.get_palette().size()).is_equal(256)


func test_import_canvas_sizes() -> void:
	var small: IndexedPicture = IndexedPicture.create(Vector2i(3, 2), _colors(4))
	IndexImage.put(small.pixels, 2, 1, 3, IndexImage.OPAQUE)
	var outcome: PictureImport.Outcome = PictureImport.from_contents(PictureContents.of_picture(small), "Small")
	assert_that(outcome.document.size).is_equal(Vector2i(8, 8))
	assert_int(outcome.document.get_layer(0).get_index(2, 1)).is_equal(3)
	assert_int(outcome.warnings.size()).is_equal(1)
	var big: IndexedPicture = IndexedPicture.create(Vector2i(1025, 4), _colors(4))
	assert_str(PictureImport.from_contents(PictureContents.of_picture(big), "Big").error).contains("1024")


func test_import_pads_the_palette_to_the_indices_used() -> void:
	var picture: IndexedPicture = IndexedPicture.create(Vector2i(8, 8), PackedColorArray([Color.RED]))
	IndexImage.put(picture.pixels, 0, 0, 5, IndexImage.OPAQUE)
	var document: Document = PictureImport.from_contents(PictureContents.of_picture(picture), "P").document
	assert_int(document.get_palette().size()).is_equal(6)
	assert_that(document.get_palette().get_color(0)).is_equal(Color.RED)


func test_gif_frames_become_layers_with_the_first_shown() -> void:
	var outcome: PictureImport.Outcome = PictureImport.read("res://tests/data/pictures/animated.gif", true)
	var document: Document = outcome.document
	assert_int(document.layer_count()).is_equal(3)
	assert_str(document.get_layer(2).name).is_equal("Frame 3")
	assert_array([document.get_layer(0).visible, document.get_layer(1).visible, document.get_layer(2).visible]) \
		.is_equal([true, false, false])
	assert_bool(document.dirty).is_false()
	assert_str(document.file_path).is_empty()
	var first: Document = PictureImport.read("res://tests/data/pictures/animated.gif", false).document
	assert_int(first.layer_count()).is_equal(1)
	assert_str(first.get_layer(0).name).is_equal("animated")


# Session and menus ---------------------------------------------------------------------

func test_session_imports_and_exports() -> void:
	var session: EditorSession = EditorSession.new(_document(256, true))
	session.document.background_index = 4
	assert_str(session.export_picture(_path("s.bmp"), 0.0)).is_empty()
	assert_str(session.export_warnings[0]).contains("index 4")
	assert_str(session.export_animated_gif(_path("s.gif"))).is_empty()
	assert_str(session.export_sprite_sheet(_path("s.png"), true)).is_empty()
	assert_str(session.export_layer_pngs(_path("l.png"), 0.0)).is_empty()
	assert_str(session.export_rgba_png(_path("r.png"), 0.0)).is_empty()
	session.document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 2, 3.0))
	assert_bool(session.ilbm_problems().is_empty()).is_false()
	assert_str(session.import_picture(_path("s.bmp"))).is_empty()
	assert_that(session.document.size).is_equal(Vector2i(21, 13))
	assert_int(session.undo_stack.undo_count()).is_equal(0)
	assert_str(session.import_picture(_path("missing.png"))).is_not_empty()
	assert_that(session.document.size).is_equal(Vector2i(21, 13))


func test_session_export_commits_the_floating_selection() -> void:
	var session: EditorSession = EditorSession.new(_document(20, false))
	session.select_all()
	session.lift_selection()
	session.move_float(Vector2i(1, 0))
	assert_bool(session.is_floating()).is_true()
	assert_str(session.export_picture(_path("f.png"), 0.0)).is_empty()
	assert_bool(session.is_floating()).is_false()


func test_file_menu_offers_import_and_the_exports() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var menu: PopupMenu = screen.find_child("File", true, false) as PopupMenu
	var labels: Array[String] = []
	for at: int in menu.item_count:
		labels.append(menu.get_item_text(at))
	for wanted: String in ["Import Picture…", "Export Picture…", "Export Truecolour PNG…", "Export Layers as PNG…",
			"Export Animated GIF…", "Export Sprite Strip…", "Export Sprite Grid…"]:
		assert_array(labels).contains([wanted])


func test_main_screen_imports_and_exports_by_path() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	assert_str(screen.import_from("res://tests/data/pictures/indexed.png")).is_empty()
	assert_that(screen.session.document.size).is_equal(Vector2i(23, 17))
	assert_str(screen.export_base_name()).is_equal("indexed")
	screen.run_file_item(MainScreen.FileItem.EXPORT)
	assert_str(screen.export_to(_path("plain"))).is_empty()
	assert_bool(FileAccess.file_exists(_path("plain.png"))).is_true()
	screen.run_file_item(MainScreen.FileItem.EXPORT_ANIMATED_GIF)
	assert_str(screen.export_to(_path("moving"))).is_empty()
	assert_bool(FileAccess.file_exists(_path("moving.gif"))).is_true()
	screen.run_file_item(MainScreen.FileItem.EXPORT_SPRITE_GRID)
	assert_str(screen.export_to(_path("sheet.png"))).is_empty()
	assert_bool(FileAccess.file_exists(_path("sheet.json"))).is_true()
	screen.session.new_document(Vector2i(8, 8))
	assert_str(screen.export_base_name()).is_equal(MainScreen.UNTITLED)
