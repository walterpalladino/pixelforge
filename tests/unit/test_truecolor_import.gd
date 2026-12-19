extends GdUnitTestSuite
## M5-12 to M5-15: nearest colour in OKLab, dithering, median cut keeping
## entries, and the truecolour import (conversion, session, dialog, menus).

const SEED: int = 512

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("truecolor")


func _flat(size: Vector2i, color: Color) -> Image:
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _gradient(size: Vector2i) -> Image:
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in size.y:
		for x: int in size.x:
			image.set_pixel(x, y, Color8(x * 255 / maxi(1, size.x - 1), y * 255 / maxi(1, size.y - 1), 90))
	return image


func _index_at(picture: Image, x: int, y: int) -> int:
	return IndexImage.get_index(picture, x, y)


func _session(colors: PackedColorArray = Palette.grayscale(16).get_colors()) -> EditorSession:
	var document: Document = Document.create(Vector2i(16, 12), Palette.new(colors, "Doc"))
	document.get_layer(0).set_pixel(1, 1, 3)
	return EditorSession.new(document)


# Nearest colour (M5-12) --------------------------------------------------------------

func test_nearest_agrees_with_a_full_search() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED
	for trial: int in 5:
		var colors: PackedColorArray = PackedColorArray()
		for index: int in random.randi_range(2, 64):
			colors.append(Color8(random.randi_range(0, 255), random.randi_range(0, 255), random.randi_range(0, 255)))
		# A repeated entry: the lower index wins, as in Oklab.nearest().
		colors.append(colors[0])
		var mapper: ColorMapper = ColorMapper.new(colors)
		for probe: int in 300:
			var color: Color = Color8(random.randi_range(0, 255), random.randi_range(0, 255), random.randi_range(0, 255))
			assert_int(mapper.nearest(color)).is_equal(Oklab.nearest(color, colors))
		assert_int(mapper.nearest(colors[0])).is_equal(0)


func test_mapping_keeps_exact_colours_and_transparency() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color8(200, 30, 30), Color.WHITE])
	var image: Image = _flat(Vector2i(3, 1), Color8(200, 30, 30))
	image.set_pixel(0, 0, Color.WHITE)
	image.set_pixel(2, 0, Color(1, 1, 1, 0.4))
	var mapped: Image = ColorMapper.new(colors).map(image)
	assert_int(_index_at(mapped, 0, 0)).is_equal(2)
	assert_int(_index_at(mapped, 1, 0)).is_equal(1)
	assert_int(IndexImage.get_coverage(mapped, 2, 0)).is_equal(0)


func test_mapping_can_use_only_the_first_entries() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.GRAY, Color.WHITE])
	assert_int(ColorMapper.new(colors, 2).nearest(Color.WHITE)).is_equal(1)


# Dithering (M5-13) ------------------------------------------------------------------

func _share_of(mapped: Image, index: int) -> float:
	var found: int = 0
	for y: int in mapped.get_height():
		for x: int in mapped.get_width():
			if _index_at(mapped, x, y) == index:
				found += 1
	return float(found) / (mapped.get_width() * mapped.get_height())


func test_ordered_dithering_mixes_a_colour_between_two_entries() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE])
	# Half the light of white: pixels seen together average in linear light (L-08).
	var middle: Image = _flat(Vector2i(8, 8), Oklab.to_color(Oklab.from_linear(Vector3(0.5, 0.5, 0.5))))
	var mapped: Image = ColorMapper.new(colors).map(middle, ColorMapper.Dithering.ORDERED)
	assert_float(_share_of(mapped, 1)).is_between(0.375, 0.625)
	# The Bayer pattern repeats every 4 pixels, anchored to the corner.
	for y: int in 4:
		for x: int in 4:
			assert_int(_index_at(mapped, x + 4, y + 4)).is_equal(_index_at(mapped, x, y))
	var none: Image = ColorMapper.new(colors).map(middle, ColorMapper.Dithering.NONE)
	assert_float(_share_of(none, 1)).is_in([0.0, 1.0])


func test_ordered_dithering_leaves_palette_colours_alone() -> void:
	var colors: PackedColorArray = Palette.grayscale(16).get_colors()
	var image: Image = Image.create_empty(16, 4, false, Image.FORMAT_RGBA8)
	for y: int in 4:
		for x: int in 16:
			image.set_pixel(x, y, colors[x])
	var mapped: Image = ColorMapper.new(colors).map(image, ColorMapper.Dithering.ORDERED)
	for y: int in 4:
		for x: int in 16:
			assert_int(_index_at(mapped, x, y)).is_equal(x)


func test_ordered_dithering_mixes_hues_too() -> void:
	# Purple between a red and a blue: both appear, in a pattern averaging to it.
	var colors: PackedColorArray = PackedColorArray([Color8(220, 0, 60), Color8(60, 0, 220)])
	var purple: Color = Oklab.to_color(Oklab.from_linear((Oklab.linear_of(colors[0]) + Oklab.linear_of(colors[1])) * 0.5))
	var mapped: Image = ColorMapper.new(colors).map(_flat(Vector2i(4, 4), purple), ColorMapper.Dithering.ORDERED)
	assert_float(_share_of(mapped, 0)).is_between(0.375, 0.625)
	var plan: PackedByteArray = ColorMapper.new(colors).plan(purple.to_rgba32() >> 8)
	assert_int(plan.size()).is_equal(16)


func test_floyd_steinberg_keeps_the_average_colour() -> void:
	# A colour inside the palette's reach: mixed from red, white and black in
	# linear light, as pixels seen together mix.
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE, Color8(255, 0, 0)])
	var target: Vector3 = Oklab.linear_of(colors[2]) * 0.5 + Oklab.linear_of(colors[1]) * 0.3 \
		+ Oklab.linear_of(colors[0]) * 0.2
	var wanted: Color = Oklab.to_color(Oklab.from_linear(target))
	var mapped: Image = ColorMapper.new(colors).map(_flat(Vector2i(32, 32), wanted), ColorMapper.Dithering.FLOYD_STEINBERG)
	var total: Vector3 = Vector3.ZERO
	var used: Dictionary[int, bool] = {}
	for y: int in 32:
		for x: int in 32:
			total += Oklab.linear_of(colors[_index_at(mapped, x, y)])
			used[_index_at(mapped, x, y)] = true
	var mean: Vector3 = Oklab.from_linear(total / (32.0 * 32.0))
	assert_float(mean.distance_to(Oklab.from_color(wanted))).is_less(0.02)
	assert_int(used.size()).is_equal(3)


func test_floyd_steinberg_skips_transparent_pixels() -> void:
	var image: Image = _flat(Vector2i(4, 4), Color8(128, 128, 128))
	image.set_pixel(1, 1, Color(0, 0, 0, 0))
	var mapped: Image = ColorMapper.new(PackedColorArray([Color.BLACK, Color.WHITE])) \
		.map(image, ColorMapper.Dithering.FLOYD_STEINBERG)
	assert_int(IndexImage.get_coverage(mapped, 1, 1)).is_equal(0)
	assert_int(IndexImage.get_coverage(mapped, 2, 1)).is_equal(255)


# Median cut keeping entries (M5-14) ----------------------------------------------------

func test_kept_entries_come_first_and_are_not_repeated() -> void:
	var image: Image = _flat(Vector2i(4, 1), Color.RED)
	image.set_pixel(1, 0, Color.WHITE)
	image.set_pixel(2, 0, Color.BLACK)
	var keep: PackedColorArray = PackedColorArray([Color.WHITE, Color.BLUE])
	var colors: PackedColorArray = Quantizer.palette_for(image, 8, keep)
	assert_that(colors).is_equal(PackedColorArray([Color.WHITE, Color.BLUE, Color.BLACK, Color.RED]))
	assert_that(Quantizer.palette_for(image, 2, PackedColorArray([Color.GRAY, Color.GREEN, Color.BLUE]))) \
		.is_equal(PackedColorArray([Color.GRAY, Color.GREEN]))


func test_median_cut_spends_new_colours_where_kept_ones_do_not_reach() -> void:
	# Many reds and many blues; red is kept, so the one new colour goes to blue.
	var image: Image = Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
	for y: int in 40:
		for x: int in 40:
			image.set_pixel(x, y, Color8(200 + x % 20, y % 7, 10) if x < 20 else Color8(10, y % 9, 180 + x % 20))
	var colors: PackedColorArray = Quantizer.palette_for(image, 2, PackedColorArray([Color8(210, 3, 10)]))
	assert_int(colors.size()).is_equal(2)
	assert_that(colors[0]).is_equal(Color8(210, 3, 10))
	assert_int(colors[1].b8).is_greater(150)


# Conversion -------------------------------------------------------------------------

func test_map_mode_uses_the_current_palette() -> void:
	var options: PictureImport.Options = PictureImport.Options.new()
	options.mode = PictureImport.Mode.MAP
	var palette: PackedColorArray = Palette.grayscale(4).get_colors()
	var conversion: PictureImport.Conversion = PictureImport.convert_picture(_gradient(Vector2i(8, 8)), options, palette)
	assert_that(conversion.picture.colors).is_equal(palette)


func test_generate_mode_keeps_entries_and_snaps_new_ones() -> void:
	var options: PictureImport.Options = PictureImport.Options.new()
	options.count = 12
	options.keep = 2
	var palette: PackedColorArray = PackedColorArray([Color8(1, 2, 3), Color8(250, 251, 252), Color.RED])
	var conversion: PictureImport.Conversion = PictureImport.convert_picture(_gradient(Vector2i(32, 32)), options, palette, 4)
	var colors: PackedColorArray = conversion.picture.colors
	assert_int(colors.size()).is_equal(12)
	assert_that(colors[0]).is_equal(Color8(1, 2, 3))
	assert_that(colors[1]).is_equal(Color8(250, 251, 252))
	for at: int in range(2, 12):
		assert_that(colors[at]).is_equal(Palette.snap(colors[at], 4))
	assert_str(conversion.warnings[0]).contains("12")


# Session ------------------------------------------------------------------------------

func test_conversion_into_a_new_document() -> void:
	var session: EditorSession = _session()
	var conversion: PictureImport.Conversion = PictureImport.convert_picture(_gradient(Vector2i(20, 10)),
		PictureImport.Options.new(), session.document.get_palette().get_colors())
	assert_str(session.place_conversion(conversion, PictureImport.Target.DOCUMENT, "Grad")).is_empty()
	assert_that(session.document.size).is_equal(Vector2i(20, 10))
	assert_str(session.document.get_palette().name).is_equal("Grad")
	assert_bool(IndexImage.same(session.document.get_layer(0).get_image(), conversion.picture.pixels)).is_true()


func test_conversion_into_a_layer_is_one_undo_step() -> void:
	var session: EditorSession = _session(Palette.grayscale(4).get_colors())
	var before: PackedColorArray = session.document.get_palette().get_colors()
	var options: PictureImport.Options = PictureImport.Options.new()
	options.keep = 4
	options.count = 10
	var conversion: PictureImport.Conversion = PictureImport.convert_picture(_gradient(Vector2i(30, 5)), options, before)
	assert_str(session.place_conversion(conversion, PictureImport.Target.LAYER, "Pic")).is_empty()
	assert_int(session.document.layer_count()).is_equal(2)
	assert_str(session.get_active_layer().name).is_equal("Pic")
	assert_int(session.document.get_palette().size()).is_equal(10)
	assert_that(session.document.get_palette().get_colors().slice(0, 4)).is_equal(before)
	assert_int(session.document.get_layer(0).get_index(1, 1)).is_equal(3)
	assert_str(session.open_warnings[session.open_warnings.size() - 1]).contains("cut off")
	assert_int(session.get_active_layer().get_index(29 % 16, 0)).is_equal(IndexImage.get_index(conversion.picture.pixels, 13, 0))
	session.undo()
	assert_int(session.document.layer_count()).is_equal(1)
	assert_that(session.document.get_palette().get_colors()).is_equal(before)
	assert_object(session.get_active_layer()).is_same(session.document.get_layer(0))
	session.redo()
	assert_int(session.document.layer_count()).is_equal(2)
	assert_int(session.document.get_palette().size()).is_equal(10)
	assert_str(session.get_active_layer().name).is_equal("Pic")


func test_a_layer_cannot_change_the_palette_s_own_entries() -> void:
	var session: EditorSession = _session()
	var other: PictureImport.Conversion = PictureImport.convert_picture(_gradient(Vector2i(4, 4)), PictureImport.Options.new(),
		PackedColorArray())
	assert_str(session.place_conversion(other, PictureImport.Target.LAYER, "X")).is_not_empty()
	session.document.get_palette().locked = true
	var options: PictureImport.Options = PictureImport.Options.new()
	options.keep = 16
	options.count = 20
	var grows: PictureImport.Conversion = PictureImport.convert_picture(_gradient(Vector2i(4, 4)), options,
		session.document.get_palette().get_colors())
	assert_str(session.place_conversion(grows, PictureImport.Target.LAYER, "X")).contains("locked")
	assert_int(session.document.layer_count()).is_equal(1)


# Dialog and menus ------------------------------------------------------------------------

func test_dialog_shows_the_result_it_will_place() -> void:
	var session: EditorSession = _session()
	var dialog: TruecolorImportDialog = auto_free(TruecolorImportDialog.new())
	dialog.set_session(session)
	dialog.prepare(_gradient(Vector2i(24, 16)), "Grad", PictureImport.Target.DOCUMENT)
	assert_int(dialog.get_options().mode).is_equal(PictureImport.Mode.GENERATE)
	var options: PictureImport.Options = dialog.get_options()
	options.count = 8
	options.dithering = ColorMapper.Dithering.FLOYD_STEINBERG
	dialog.set_options(options)
	var shown: PictureImport.Conversion = dialog.get_conversion()
	assert_int(shown.picture.colors.size()).is_equal(8)
	assert_str(dialog.apply()).is_empty()
	assert_bool(IndexImage.same(session.document.get_layer(0).get_image(), shown.picture.pixels)).is_true()


func test_dialog_limits_for_a_new_layer() -> void:
	var session: EditorSession = _session()
	var dialog: TruecolorImportDialog = auto_free(TruecolorImportDialog.new())
	dialog.set_session(session)
	dialog.prepare(_gradient(Vector2i(8, 8)), "Grad", PictureImport.Target.LAYER)
	assert_int(dialog.get_options().mode).is_equal(PictureImport.Mode.MAP)
	var options: PictureImport.Options = dialog.get_options()
	options.mode = PictureImport.Mode.GENERATE
	options.keep = 0
	options.count = 4
	dialog.set_options(options)
	# The whole palette stays; at least one new colour.
	assert_int(dialog.get_options().keep).is_equal(16)
	assert_int(dialog.get_options().count).is_equal(17)
	session.document.get_palette().locked = true
	dialog.set_options(options)
	assert_bool(dialog.is_generate_allowed()).is_false()
	assert_int(dialog.get_options().mode).is_equal(PictureImport.Mode.MAP)
	assert_str(dialog.apply()).is_empty()
	assert_int(session.document.layer_count()).is_equal(2)


func test_main_screen_sends_truecolour_files_through_the_dialog() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var path: String = _folder + "/photo.png"
	_gradient(Vector2i(20, 20)).save_png(path)
	var document: Document = screen.session.document
	assert_str(screen.import_from(path)).is_empty()
	# Nothing happens until the dialog is confirmed.
	assert_object(screen.session.document).is_same(document)
	assert_str(screen.finish_truecolor_import()).is_empty()
	assert_that(screen.session.document.size).is_equal(Vector2i(20, 20))
	assert_str(screen.export_base_name()).is_equal("photo")
	assert_str(screen.import_layer_from("res://tests/data/pictures/indexed.png")).is_empty()
	assert_str(screen.finish_truecolor_import()).is_empty()
	assert_int(screen.session.document.layer_count()).is_equal(2)
	var menu: PopupMenu = screen.find_child("Layer", true, false) as PopupMenu
	var labels: Array[String] = []
	for at: int in menu.item_count:
		labels.append(menu.get_item_text(at))
	assert_array(labels).contains(["Import Picture as Layer…"])


func test_big_pictures_preview_reduced_but_import_whole() -> void:
	var session: EditorSession = _session()
	var dialog: TruecolorImportDialog = auto_free(TruecolorImportDialog.new())
	dialog.set_session(session)
	dialog.prepare(_gradient(Vector2i(640, 400)), "Big", PictureImport.Target.DOCUMENT)
	assert_bool(dialog.is_reduced()).is_true()
	assert_int(dialog.get_conversion().picture.size.x * dialog.get_conversion().picture.size.y) \
		.is_less_equal(TruecolorImportDialog.PREVIEW_PIXELS)
	assert_str(dialog.apply()).is_empty()
	assert_that(session.document.size).is_equal(Vector2i(640, 400))
	assert_that(session.document.get_palette().get_colors()).is_equal(dialog.get_conversion().picture.colors)
