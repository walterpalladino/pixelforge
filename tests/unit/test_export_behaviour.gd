extends GdUnitTestSuite
## M5-16 to M5-18: what exports do with what a file cannot hold. Transparent
## pixels filled with a chosen index, palette blending baked or left out for one
## palette, and Reference layers kept out of every export.

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("export_behaviour")


func _path(file: String) -> String:
	return _folder + "/" + file


func _colors(count: int) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		colors.append(Color8(index * 37 % 256, 255 - index * 5 % 256, index * 11 % 256))
	return colors


## 12 × 8, every pixel set but (2, 3) and (7, 5) when `holes`.
func _document(count: int = 20, holes: bool = true) -> Document:
	var document: Document = Document.create(Vector2i(12, 8), Palette.new(_colors(count), "Day"))
	var layer: Layer = document.get_layer(0)
	for y: int in 8:
		for x: int in 12:
			if not (holes and (Vector2i(x, y) == Vector2i(2, 3) or Vector2i(x, y) == Vector2i(7, 5))):
				layer.set_pixel(x, y, (x + y) % count)
	return document


## Adds a darker "Night" copy of the palette and a Day-Night blend, one second each way.
func _blend(document: Document) -> Palette:
	var day: Palette = document.get_palette()
	var night: Palette = day.clone()
	night.name = "Night"
	for index: int in night.size():
		night.set_color(index, day.get_color(index).darkened(0.5))
	document.add_palette(night)
	document.palette_blend.add_stop(PaletteBlend.Stop.new(day, 0.0, 1.0))
	document.palette_blend.add_stop(PaletteBlend.Stop.new(night, 0.0, 1.0))
	document.palette_blend.enabled = true
	return night


func _read(path: String) -> IndexedPicture:
	return PictureFile.read(path).frames[0]


# M5-16 Transparency fill ---------------------------------------------------------------

func test_fill_reason_says_when_transparent_pixels_cannot_stay() -> void:
	var document: Document = _document(20, true)
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.BMP)).contains("BMP cannot keep")
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.PCX)).contains("PCX cannot keep")
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.PNG)).is_empty()
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.GIF)).is_empty()
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.ILBM)).is_empty()
	var full: Document = _document(256, true)
	assert_str(PictureExport.fill_reason(full, PictureFile.Format.PNG)).contains("All 256 colours")
	assert_str(PictureExport.fill_reason(full, PictureFile.Format.GIF)).contains("All 256 colours")
	assert_str(PictureExport.fill_reason(full, PictureFile.Format.ILBM)).is_empty()
	var solid: Document = _document(256, false)
	assert_str(PictureExport.fill_reason(solid, PictureFile.Format.BMP)).is_empty()


func test_hidden_and_reference_layers_do_not_count_as_cover() -> void:
	var document: Document = _document(20, true)
	var cover: Layer = document.new_layer("Cover")
	cover.get_image().fill(Color8(1, 255, 0))
	cover.visible = false
	document.add_layer(cover)
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.BMP)).is_not_empty()
	cover.visible = true
	assert_str(PictureExport.fill_reason(document, PictureFile.Format.BMP)).is_empty()


func test_the_chosen_index_fills_transparent_pixels() -> void:
	var document: Document = _document(20, true)
	document.background_index = 3
	for format: String in ["bmp", "pcx"]:
		var outcome: PictureExport.Outcome = PictureExport.write_picture(document, _path("f." + format), 0.0, 11)
		assert_str(outcome.error).is_empty()
		assert_str(outcome.warnings[0]).contains("index 11")
		var picture: IndexedPicture = _read(_path("f." + format))
		assert_int(IndexImage.get_index(picture.pixels, 2, 3)).is_equal(11)
		assert_int(IndexImage.get_index(picture.pixels, 7, 5)).is_equal(11)
		assert_int(IndexImage.get_index(picture.pixels, 3, 3)).is_equal(6)


func test_animated_gif_with_a_full_palette_fills_every_frame() -> void:
	var document: Document = _document(256, true)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 3, 30.0))
	var outcome: PictureExport.Outcome = PictureExport.write_animated_gif(document, _path("full.gif"), 200)
	assert_str(outcome.warnings[outcome.warnings.size() - 1]).contains("index 200")
	var contents: PictureContents = PictureFile.read(_path("full.gif"), true)
	assert_int(contents.frames.size()).is_greater(1)
	for frame: IndexedPicture in contents.frames:
		assert_int(IndexImage.get_index(frame.pixels, 2, 3)).is_equal(200)
		assert_bool(frame.has_transparency()).is_false()


func test_session_fills_with_the_background_unless_told_otherwise() -> void:
	var session: EditorSession = EditorSession.new(_document(20, true))
	session.document.background_index = 4
	assert_str(session.export_fill_reason(PictureFile.Format.BMP)).is_not_empty()
	assert_str(session.export_picture(_path("a.bmp"), 0.0)).is_empty()
	assert_int(IndexImage.get_index(_read(_path("a.bmp")).pixels, 2, 3)).is_equal(4)
	assert_str(session.export_picture(_path("b.bmp"), 0.0, true, 9)).is_empty()
	assert_int(IndexImage.get_index(_read(_path("b.bmp")).pixels, 2, 3)).is_equal(9)
	assert_str(session.export_warnings[0]).contains("index 9")


# M5-17 Smooth ranges and palette blending ----------------------------------------------

func test_smooth_ranges_export_as_step_with_a_warning() -> void:
	var document: Document = _document(20, false)
	var smooth: CycleRange = CycleRange.create(0, 7, 2.0)
	smooth.mode = CycleRange.Mode.SMOOTH
	document.get_layer(0).cycle_ranges.add(smooth)
	# Halfway between two steps: Step shows the earlier one.
	var t: float = 0.75
	var outcome: PictureExport.Outcome = PictureExport.write_picture(document, _path("s.png"), t, 0)
	assert_array(outcome.warnings).contains(["Smooth cycle ranges are exported as Step in indexed formats."])
	var picture: IndexedPicture = _read(_path("s.png"))
	var stepped: CycleRange = smooth.clone()
	stepped.mode = CycleRange.Mode.STEP
	document.get_layer(0).cycle_ranges.remove(0)
	document.get_layer(0).cycle_ranges.add(stepped)
	assert_bool(IndexImage.same(picture.pixels, FrameCompositor.indexed_at(document, t))).is_true()


func test_blending_is_baked_or_left_out_for_one_palette() -> void:
	var document: Document = _document(20, false)
	var night: Palette = _blend(document)
	assert_bool(PictureExport.blends(document)).is_true()
	var t: float = 0.5
	var baked: PictureExport.Outcome = PictureExport.write_picture(document, _path("baked.png"), t, 0)
	assert_str(baked.warnings[0]).contains("Palette blending makes colours")
	assert_that(_read(_path("baked.png")).colors).is_equal(FrameCompositor.palette_at(document, t).slice(0, 20))
	var chosen: PictureExport.Outcome = PictureExport.write_picture(document, _path("night.png"), t, 0, true, 1)
	assert_int(chosen.warnings.size()).is_equal(1)
	assert_str(chosen.warnings[0]).is_equal("Palette blending was left out: the file uses the \"Night\" palette throughout.")
	assert_that(_read(_path("night.png")).colors).is_equal(night.get_colors())


func test_animated_gif_bakes_the_blend_or_holds_one_palette() -> void:
	var document: Document = _document(20, false)
	var night: Palette = _blend(document)
	assert_str(PictureExport.write_animated_gif(document, _path("baked.gif"), 0).error).is_empty()
	var baked: PictureContents = PictureFile.read(_path("baked.gif"), true)
	assert_int(baked.frames.size()).is_greater(10)
	var outcome: PictureExport.Outcome = PictureExport.write_animated_gif(document, _path("night.gif"), 0, 1)
	assert_array(outcome.warnings).contains(["Palette blending was left out: the file uses the \"Night\" palette throughout."])
	var held: PictureContents = PictureFile.read(_path("night.gif"), true)
	# Nothing cycles, so without the blend one frame says it all.
	assert_int(held.frames.size()).is_equal(1)
	assert_that(held.frames[0].colors).is_equal(night.get_colors())


func test_ilbm_with_cycling_takes_the_chosen_palette() -> void:
	var document: Document = _document(20, false)
	var night: Palette = _blend(document)
	document.cycle_ranges.add(CycleRange.create(0, 7, 5.0))
	document.get_layer(0).use_document_ranges = true
	assert_str(PictureExport.write_picture(document, _path("n.iff"), 0.5, 0, true, 1).error).is_empty()
	var picture: IndexedPicture = _read(_path("n.iff"))
	assert_that(picture.colors).is_equal(night.get_colors())
	assert_int(picture.ranges.size()).is_equal(1)


func test_one_stop_on_another_palette_counts_as_blending() -> void:
	var document: Document = _document(20, false)
	var night: Palette = document.get_palette().clone()
	night.name = "Night"
	document.add_palette(night)
	assert_bool(PictureExport.blends(document)).is_false()
	document.palette_blend.add_stop(PaletteBlend.Stop.new(document.get_palette(), 1.0, 1.0))
	document.palette_blend.enabled = true
	assert_bool(PictureExport.blends(document)).is_false()
	document.palette_blend.set_stop(0, PaletteBlend.Stop.new(night, 1.0, 1.0))
	assert_bool(PictureExport.blends(document)).is_true()


# M5-18 Reference layers -----------------------------------------------------------------

## The document with a visible Reference layer on top that has a picture and
## Smooth ranges of its own: none of it may reach a file.
func _with_reference(document: Document) -> Document:
	var reference: Layer = document.new_layer("Ref", Layer.Kind.REFERENCE)
	var picture: Image = Image.create_empty(12, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color.RED)
	reference.reference_image = picture
	reference.get_image().fill(Color8(5, 255, 0))
	var smooth: CycleRange = CycleRange.create(0, 9, 7.0)
	smooth.mode = CycleRange.Mode.SMOOTH
	reference.cycle_ranges.add(smooth)
	document.add_layer(reference)
	return document


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


func test_reference_layers_are_left_out_of_every_export() -> void:
	var plain: Document = _document(20, true)
	plain.get_layer(0).cycle_ranges.add(CycleRange.create(0, 4, 6.0))
	var referenced: Document = _with_reference(_document(20, true))
	referenced.get_layer(0).cycle_ranges.add(CycleRange.create(0, 4, 6.0))
	var exports: Array[Callable] = []
	for extension: String in ["png", "gif", "iff", "bmp", "pcx"]:
		exports.append(func(document: Document, path: String) -> PictureExport.Outcome:
			return PictureExport.write_picture(document, path + "." + extension, 0.3, 0))
	exports.append(func(document: Document, path: String) -> PictureExport.Outcome:
		return PictureExport.write_rgba_png(document, path + ".png", 0.3))
	exports.append(func(document: Document, path: String) -> PictureExport.Outcome:
		return PictureExport.write_layer_pngs(document, path + ".png", 0.3))
	exports.append(func(document: Document, path: String) -> PictureExport.Outcome:
		return PictureExport.write_animated_gif(document, path + ".gif", 0))
	exports.append(func(document: Document, path: String) -> PictureExport.Outcome:
		return PictureExport.write_sprite_sheet(document, path + ".png", true))
	for at: int in exports.size():
		var without: PictureExport.Outcome = exports[at].call(plain, _path("plain_%d" % at))
		var mixed: PictureExport.Outcome = exports[at].call(referenced, _path("ref_%d" % at))
		assert_str(mixed.error).is_empty()
		assert_array(mixed.warnings).is_equal(without.warnings)
		assert_int(mixed.files.size()).is_equal(without.files.size())
		for file: int in mixed.files.size():
			var other: String = mixed.files[file].replace("ref_", "plain_")
			if other.ends_with(".json"):
				# The sheet's JSON names its own picture.
				assert_str(FileAccess.get_file_as_string(mixed.files[file]).replace("ref_", "plain_")) \
					.is_equal(FileAccess.get_file_as_string(other))
			else:
				assert_that(_bytes(mixed.files[file])).is_equal(_bytes(other))


func test_reference_ranges_do_not_lengthen_the_loop() -> void:
	var document: Document = _with_reference(_document(20, false))
	assert_int(CycleMath.ranges_in_use(document).size()).is_equal(0)
	assert_int(PictureExport.loop_of(document).frames).is_equal(1)
	assert_bool(PictureExport.ilbm_cycling(document).problems.is_empty()).is_true()


func test_a_document_of_reference_layers_only_exports_an_empty_picture() -> void:
	var document: Document = _document(20, false)
	document.add_layer(_with_reference(Document.create(Vector2i(12, 8))).get_layer(1).clone())
	document.remove_layer(0)
	assert_str(PictureExport.write_picture(document, _path("e.iff"), 0.0, 0).error).is_empty()
	assert_bool(_read(_path("e.iff")).has_transparency()).is_true()
	assert_str(PictureExport.write_layer_pngs(document, _path("l.png"), 0.0).error).is_not_empty()


# The dialog -----------------------------------------------------------------------------

func _screen(document: Document) -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	screen.session.set_document(document)
	return screen


func _choices(screen: MainScreen) -> ExportChoicesDialog:
	return screen.find_child("ExportChoices", true, false) as ExportChoicesDialog


func test_nothing_to_ask_exports_at_once() -> void:
	var screen: MainScreen = _screen(_document(20, true))
	screen.run_file_item(MainScreen.FileItem.EXPORT)
	assert_str(screen.export_to(_path("plain.png"))).is_empty()
	assert_bool(FileAccess.file_exists(_path("plain.png"))).is_true()
	assert_bool(_choices(screen).visible).is_false()


func test_bmp_with_holes_asks_for_the_fill_index() -> void:
	var document: Document = _document(20, true)
	document.background_index = 6
	var screen: MainScreen = _screen(document)
	screen.run_file_item(MainScreen.FileItem.EXPORT)
	assert_str(screen.export_to(_path("holes.bmp"))).is_empty()
	var dialog: ExportChoicesDialog = _choices(screen)
	assert_bool(dialog.visible).is_true()
	assert_bool(FileAccess.file_exists(_path("holes.bmp"))).is_false()
	assert_bool(dialog.is_filling()).is_true()
	assert_int(dialog.get_fill_index()).is_equal(6)
	assert_bool((dialog.find_child("Palette", true, false) as Control).is_visible_in_tree()).is_false()
	var swatch: ColorRect = dialog.find_child("FillSwatch", true, false) as ColorRect
	assert_that(swatch.color).is_equal(document.get_palette().get_color(6))
	dialog.set_fill_index(13)
	assert_that(swatch.color).is_equal(document.get_palette().get_color(13))
	dialog.get_ok_button().pressed.emit()
	assert_int(IndexImage.get_index(_read(_path("holes.bmp")).pixels, 7, 5)).is_equal(13)


func test_blending_asks_for_the_palette_and_the_fill_follows_it() -> void:
	var document: Document = _document(255, true)
	var night: Palette = _blend(document)
	night.resize(256)
	var screen: MainScreen = _screen(document)
	screen.run_file_item(MainScreen.FileItem.EXPORT_ANIMATED_GIF)
	assert_str(screen.export_to(_path("blend"))).is_empty()
	var dialog: ExportChoicesDialog = _choices(screen)
	assert_bool(dialog.visible).is_true()
	assert_int(dialog.get_palette()).is_equal(PictureExport.BAKED)
	# Day has a free entry for transparency; Night's 256 leave none.
	assert_bool(dialog.is_filling()).is_false()
	dialog.set_palette(1)
	assert_bool(dialog.is_filling()).is_true()
	dialog.set_fill_index(255)
	dialog.get_ok_button().pressed.emit()
	var contents: PictureContents = PictureFile.read(_path("blend.gif"), true)
	assert_int(contents.frames.size()).is_equal(1)
	assert_that(contents.frames[0].colors).is_equal(night.get_colors())
	assert_int(IndexImage.get_index(contents.frames[0].pixels, 2, 3)).is_equal(255)
	assert_str("\n".join(screen.session.export_warnings)).contains("\"Night\" palette")
