extends GdUnitTestSuite
## Converting a picture to a target (Image > Target, M7-06): through full colour
## (TargetConvert), fitted to the screen, then each mode's rules choose the colours
## (a ZX Spectrum cell takes the ink and paper that match its pixels best), as one
## undo step that flattens the layers or keeps them.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("convert_target")


func after_test() -> void:
	AppSettings.folder = "user://"


func _spectrum() -> TargetMode:
	return TargetProfiles.find(ZxSpectrumProfile.ID).get_mode(&"screen")


func _rgb(size: Vector2i, color: Color) -> Image:
	var picture: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	picture.fill(color)
	return picture


## A 320×200 picture in greys on two layers: a gradient below, a box above.
func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(320, 200), Palette.grayscale(16))
	var bottom: Layer = document.get_layer(0)
	for y: int in 200:
		for x: int in 320:
			bottom.set_pixel(x, y, (x >> 4) % 16)
	var top: Layer = document.new_layer("Top")
	top.get_image().fill_rect(Rect2i(100, 50, 60, 40), IndexImage.encode(15, IndexImage.OPAQUE))
	document.add_layer(top)
	document.mark_saved("")
	return EditorSession.new(document)


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


# Full colour ------------------------------------------------------------------------

func test_the_shown_picture_goes_to_full_colour() -> void:
	var document: Document = Document.create(Vector2i(4, 2), Palette.new(PackedColorArray([Color.RED, Color.BLUE])))
	document.background_index = 1
	document.get_layer(0).set_pixel(0, 0, 0)
	var hidden: Layer = document.new_layer("Hidden")
	hidden.set_pixel(1, 0, 0)
	hidden.visible = false
	document.add_layer(hidden)
	var rgb: Image = TargetConvert.shown_rgb(document)
	assert_int(rgb.get_format()).is_equal(Image.FORMAT_RGBA8)
	assert_object(rgb.get_pixel(0, 0)).is_equal(Color.RED)
	# Clear pixels show the background; hidden layers do not show.
	assert_object(rgb.get_pixel(1, 0)).is_equal(Color.BLUE)


func test_pictures_are_fitted_to_the_screen() -> void:
	var picture: Image = _rgb(Vector2i(320, 200), Color.RED)
	var fill: Color = Color.BLACK
	var fit: Image = TargetConvert.fitted(picture, Vector2i(256, 192), TargetConvert.Fit.SCALE_TO_FIT, fill)
	assert_that(fit.get_size()).is_equal(Vector2i(256, 192))
	# 256×160, centred: 16 rows of fill above and below.
	assert_object(fit.get_pixel(0, 15)).is_equal(Color.BLACK)
	assert_object(fit.get_pixel(0, 16)).is_equal(Color.RED)
	assert_object(fit.get_pixel(255, 175)).is_equal(Color.RED)
	assert_object(fit.get_pixel(0, 176)).is_equal(Color.BLACK)
	var stretched: Image = TargetConvert.fitted(picture, Vector2i(256, 192), TargetConvert.Fit.STRETCH, fill)
	assert_object(stretched.get_pixel(0, 0)).is_equal(Color.RED)
	var small: Image = _rgb(Vector2i(200, 100), Color.RED)
	var cropped: Image = TargetConvert.fitted(small, Vector2i(256, 192), TargetConvert.Fit.CROP, fill)
	assert_object(cropped.get_pixel(27, 45)).is_equal(Color.BLACK)
	assert_object(cropped.get_pixel(28, 46)).is_equal(Color.RED)
	# Index pictures too, filled with clear pixels.
	var indices: Image = IndexImage.create(Vector2i(8, 8))
	indices.fill(IndexImage.encode(3, IndexImage.OPAQUE))
	var clear: Color = IndexImage.encode(0, IndexImage.TRANSPARENT)
	var wide: Image = TargetConvert.fitted(indices, Vector2i(16, 8), TargetConvert.Fit.SCALE_TO_FIT, clear)
	assert_int(IndexImage.get_coverage(wide, 0, 0)).is_equal(IndexImage.TRANSPARENT)
	assert_int(IndexImage.get_index(wide, 4, 0)).is_equal(3)



func test_fitting_keeps_the_seen_shape_when_pixels_differ() -> void:
	# A 4:3 photo (square pixels) to the C64's multicolour screen, pixels 1.87
	# wide: 143 of them across (143 × 1.87 / 200 is 4:3), not 160 × 120.
	var photo: Image = Image.create_empty(640, 480, false, Image.FORMAT_RGBA8)
	photo.fill(Color.RED)
	var fitted: Image = TargetConvert.fitted(photo, Vector2i(160, 200), TargetConvert.Fit.SCALE_TO_FIT, Color.BLACK,
		false, 1.0, 1.87)
	var red_columns: int = 0
	for x: int in 160:
		if fitted.get_pixel(x, 100) == Color.RED:
			red_columns += 1
	assert_int(red_columns).is_between(142, 144)
	assert_object(fitted.get_pixel(80, 0)).is_equal(Color.RED)
	assert_object(fitted.get_pixel(80, 199)).is_equal(Color.RED)
	assert_object(fitted.get_pixel(2, 100)).is_equal(Color.BLACK)
	# Cropping keeps the seen size: 640 square pixels are 342 C64 ones, cut to 160.
	var cropped: Image = TargetConvert.fitted(photo, Vector2i(160, 200), TargetConvert.Fit.CROP, Color.BLACK,
		false, 1.0, 1.87)
	assert_object(cropped.get_pixel(0, 100)).is_equal(Color.RED)
	assert_object(cropped.get_pixel(159, 100)).is_equal(Color.RED)
	# Equal aspects: as before.
	assert_object(TargetConvert.fitted(photo, Vector2i(160, 200), TargetConvert.Fit.SCALE_TO_FIT, Color.BLACK,
		false, 1.87, 1.87).get_pixel(80, 20)).is_equal(Color.BLACK)


func test_a_photo_converts_to_c64_multicolour_at_its_own_proportions() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(640, 480),
		Palette.new(PackedColorArray([Color.BLACK, Color.WHITE]), "BW")))
	session.get_active_layer().get_image().fill(IndexImage.encode(1, IndexImage.OPAQUE))
	session.get_active_layer().mark_changed(Rect2i(0, 0, 640, 480))
	assert_str(session.convert_to_target(C64Profile.ID, &"multicolor", &"screen", TargetConvert.Fit.SCALE_TO_FIT,
		true)).is_empty()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(160, 200))
	assert_float(document.pixel_aspect).is_equal_approx(1.87, 0.001)
	var colors: PackedColorArray = document.get_palette().get_colors()
	var light_columns: int = 0
	for x: int in 160:
		if colors[session.get_active_layer().get_index(x, 100)].v > 0.9:
			light_columns += 1
	# Seen at 1.87: about 268 × 200, 4:3 as the photo.
	assert_int(light_columns).is_between(141, 145)


# Spectrum ---------------------------------------------------------------------------

func test_a_cell_takes_its_exact_colours() -> void:
	var mode: TargetMode = _spectrum()
	var rgb: Image = _rgb(Vector2i(8, 8), Color.RED)
	rgb.fill_rect(Rect2i(0, 4, 8, 4), Color.BLUE)
	var picture: Image = mode.convert(rgb, mode.starting_palette(), 0)
	assert_int(IndexImage.get_index(picture, 0, 0)).is_equal(10)
	assert_int(IndexImage.get_index(picture, 0, 7)).is_equal(9)


func test_a_cell_takes_the_pair_that_matches_best() -> void:
	var mode: TargetMode = _spectrum()
	# Bright red and normal white: nearest each would mix the halves.
	var rgb: Image = _rgb(Vector2i(8, 8), Color8(255, 0, 0))
	rgb.fill_rect(Rect2i(0, 5, 8, 3), Color8(0xd7, 0xd7, 0xd7))
	var picture: Image = mode.convert(rgb, mode.starting_palette(), 0)
	var rule: TargetRule = mode.rules[0]
	assert_array(rule.check(picture, 0, Rect2i(0, 0, 8, 8))).is_empty()
	# The half with the smaller total difference wins: normal red and white
	# (40 reds off a little), or bright red and white (24 whites off a little).
	var colors: PackedColorArray = mode.starting_palette().get_colors()
	var normal: float = 40.0 * Oklab.distance_squared(Color8(255, 0, 0), colors[2])
	var bright: float = 24.0 * Oklab.distance_squared(Color8(0xd7, 0xd7, 0xd7), colors[15])
	var red: int = 2 if normal < bright else 10
	assert_int(IndexImage.get_index(picture, 0, 0)).is_equal(red)
	assert_int(IndexImage.get_index(picture, 0, 7)).is_equal(red + 5)
	# A third colour goes to the nearest of the two.
	rgb.fill_rect(Rect2i(0, 0, 1, 1), Color8(250, 30, 30))
	picture = mode.convert(rgb, mode.starting_palette(), 0)
	assert_int(IndexImage.get_index(picture, 0, 0)).is_equal(red)


func test_any_picture_converts_without_clashes() -> void:
	var mode: TargetMode = _spectrum()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 3
	var rgb: Image = Image.create_empty(64, 48, false, Image.FORMAT_RGBA8)
	for y: int in 48:
		for x: int in 64:
			rgb.set_pixel(x, y, Color8(random.randi_range(0, 255), random.randi_range(0, 255), random.randi_range(0, 255)))
	var picture: Image = mode.convert(rgb, mode.starting_palette(), 0)
	assert_array(mode.rules[0].check(picture, 0, Rect2i(0, 0, 64, 48))).is_empty()


func test_cells_choose_among_all_entries_elsewhere() -> void:
	# The generic cell rule: 2 of 4 colours per cell, any pair.
	var rule: CellColorsRule = CellColorsRule.new(Vector2i(4, 4), 2)
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.RED, Color.GREEN, Color.WHITE])
	var rgb: Image = _rgb(Vector2i(4, 4), Color.RED)
	rgb.fill_rect(Rect2i(0, 0, 4, 1), Color.GREEN)
	rgb.fill_rect(Rect2i(0, 3, 1, 1), Color(0.9, 0.9, 0.9))
	var into: Image = TargetConvert.nearest_picture(rgb, colors, 4)
	rule.convert(rgb, colors, 4, 0, into)
	assert_array(rule.check(into, 0, Rect2i(0, 0, 4, 4))).is_empty()
	assert_int(IndexImage.get_index(into, 1, 1)).is_equal(1)
	assert_int(IndexImage.get_index(into, 1, 0)).is_equal(2)
	# A free background is there on top.
	var multi: CellColorsRule = CellColorsRule.new(Vector2i(4, 4), 1, true)
	into = TargetConvert.nearest_picture(rgb, colors, 4)
	multi.convert(rgb, colors, 4, 2, into)
	assert_array(multi.check(into, 2, Rect2i(0, 0, 4, 4))).is_empty()
	assert_int(IndexImage.get_index(into, 1, 0)).is_equal(2)
	assert_int(IndexImage.get_index(into, 1, 1)).is_equal(1)


# Dithering --------------------------------------------------------------------------

## The cell's colours and how many pixels take each.
func _uses(picture: Image, place: Rect2i) -> Dictionary[int, int]:
	var uses: Dictionary[int, int] = {}
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = IndexImage.get_index(picture, x, y)
			uses[index] = uses.get(index, 0) + 1
	return uses


## How far the picture's average colour over `place` (in linear light, as the eye
## blends pixels) looks from `color` (OKLab).
func _average_error(picture: Image, colors: PackedColorArray, place: Rect2i, color: Color) -> float:
	var total: Vector3 = Vector3.ZERO
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			total += Oklab.linear_of(colors[IndexImage.get_index(picture, x, y)])
	return Oklab.from_linear(total / float(place.get_area())).distance_to(Oklab.from_color(color))


func test_dithering_mixes_a_cell_s_two_colours() -> void:
	var mode: TargetMode = _spectrum()
	var palette: Palette = mode.starting_palette()
	var orange: Color = Color8(255, 140, 0)
	var rgb: Image = _rgb(Vector2i(8, 8), orange)
	var cell: Rect2i = Rect2i(0, 0, 8, 8)
	var plain: Image = mode.convert(rgb, palette, 0)
	assert_int(_uses(plain, cell).size()).is_equal(1)
	for dithering: ColorMapper.Dithering in [ColorMapper.Dithering.ORDERED, ColorMapper.Dithering.FLOYD_STEINBERG]:
		var mixed: Image = mode.convert(rgb, palette, 0, dithering)
		var uses: Dictionary[int, int] = _uses(mixed, cell)
		# Red and yellow of one half, in a share that averages nearer orange.
		assert_int(uses.size()).is_equal(2)
		assert_array(mode.rules[0].check(mixed, 0, cell)).is_empty()
		var reds: int = uses.get(2, 0) + uses.get(10, 0)
		var yellows: int = uses.get(6, 0) + uses.get(14, 0)
		assert_int(reds + yellows).is_equal(64)
		assert_float(_average_error(mixed, palette.get_colors(), cell, orange)) \
			.is_less(_average_error(plain, palette.get_colors(), cell, orange))


func test_cells_mix_in_linear_light() -> void:
	# Half the light of white is sRGB 188: about half the pixels white, not 3/4
	# as a mix made in OKLab (L 0.5 is sRGB 119) would plan.
	var rule: CellColorsRule = CellColorsRule.new(Vector2i(8, 8), 2)
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE, Color.RED, Color.BLUE])
	var grey: Color = Oklab.to_color(Oklab.from_linear(Vector3(0.5, 0.5, 0.5)))
	var rgb: Image = _rgb(Vector2i(8, 8), grey)
	for dithering: ColorMapper.Dithering in [ColorMapper.Dithering.ORDERED, ColorMapper.Dithering.FLOYD_STEINBERG]:
		var into: Image = TargetConvert.nearest_picture(rgb, colors, 4)
		rule.convert(rgb, colors, 4, 0, into, dithering)
		var uses: Dictionary[int, int] = _uses(into, Rect2i(0, 0, 8, 8))
		assert_int(uses.get(0, 0) + uses.get(1, 0)).is_equal(64)
		assert_int(uses.get(1, 0)).is_between(24, 40)
		# Error diffusion over a lone 8×8 cell lands near, not on, the average.
		assert_float(_average_error(into, colors, Rect2i(0, 0, 8, 8), grey)).is_less(0.04)


func test_cells_offer_their_best_few_choices_in_order() -> void:
	# One colour, dark orange, against black, white, red and yellow: each pair's
	# cost with mixes; best first, the first as best_colors() gives it.
	var rule: CellColorsRule = CellColorsRule.new(Vector2i(4, 4), 2)
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE, Color.RED, Color.YELLOW])
	var rgb: Image = _rgb(Vector2i(4, 4), Color8(200, 100, 0))
	var into: Image = TargetConvert.nearest_picture(rgb, colors, 4)
	rule.convert(rgb, colors, 4, 0, into, ColorMapper.Dithering.ORDERED)
	assert_array(_uses(into, Rect2i(0, 0, 4, 4)).keys()).contains_exactly_in_any_order([2, 3])
	var distances: PackedFloat32Array = PackedFloat32Array()
	var lab: Vector3 = Oklab.from_color(Color8(200, 100, 0))
	for color: Color in colors:
		distances.append(lab.distance_squared_to(Oklab.from_color(color)))
	var all: PackedByteArray = PackedByteArray([0, 1, 2, 3])
	var choices: Array[PackedByteArray] = rule.best_choices(distances, PackedInt32Array([16]), 4, [all], -1,
		PackedFloat32Array(), 3)
	assert_int(choices.size()).is_equal(3)
	assert_array(Array(choices[0])).is_equal(Array(rule.best_colors(distances, PackedInt32Array([16]), 4, [all], -1)))
	# Six pairs, three kept.
	assert_int(rule.best_choices(distances, PackedInt32Array([16]), 4, [all], -1, PackedFloat32Array(), 9).size()) \
		.is_equal(6)


func test_a_colour_the_palette_has_is_not_dithered() -> void:
	var mode: TargetMode = _spectrum()
	var rgb: Image = _rgb(Vector2i(8, 8), Color8(0, 0xd7, 0))
	for dithering: ColorMapper.Dithering in [ColorMapper.Dithering.ORDERED, ColorMapper.Dithering.FLOYD_STEINBERG]:
		var picture: Image = mode.convert(rgb, mode.starting_palette(), 0, dithering)
		assert_array(_uses(picture, Rect2i(0, 0, 8, 8)).keys()).contains_exactly([4])


func test_dithered_pictures_convert_without_clashes() -> void:
	var mode: TargetMode = _spectrum()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	var rgb: Image = Image.create_empty(64, 48, false, Image.FORMAT_RGBA8)
	for y: int in 48:
		for x: int in 64:
			rgb.set_pixel(x, y, Color8(random.randi_range(0, 255), random.randi_range(0, 255), random.randi_range(0, 255)))
	for dithering: ColorMapper.Dithering in [ColorMapper.Dithering.ORDERED, ColorMapper.Dithering.FLOYD_STEINBERG]:
		var picture: Image = mode.convert(rgb, mode.starting_palette(), 0, dithering)
		assert_array(mode.rules[0].check(picture, 0, Rect2i(0, 0, 64, 48))).is_empty()


# Session ----------------------------------------------------------------------------

func test_converting_and_flattening_in_one_undo_step() -> void:
	var session: EditorSession = _session()
	assert_bool(session.suits_target(ZxSpectrumProfile.ID, &"screen", &"screen")).is_false()
	assert_str(session.convert_to_target(ZxSpectrumProfile.ID, &"screen", &"screen",
		TargetConvert.Fit.SCALE_TO_FIT, true)).is_empty()
	var document: Document = session.document
	assert_that(document.size).is_equal(Vector2i(256, 192))
	assert_int(document.layer_count()).is_equal(1)
	assert_str(document.get_layer(0).name).is_equal("Converted")
	assert_str(document.get_palette().name).is_equal("ZX Spectrum")
	assert_bool(document.get_palette().locked).is_true()
	assert_str(String(document.preset_id)).is_equal("zx_spectrum")
	assert_str(TargetCheck.target_text(document)).is_equal("zx_spectrum / screen / screen")
	assert_int(session.clashes.count()).is_equal(0)
	assert_bool(session.suits_target(ZxSpectrumProfile.ID, &"screen", &"screen")).is_true()
	assert_str(session.undo_stack.undo_label()).is_equal("Convert to ZX Spectrum, Screen")
	assert_int(session.undo_stack.undo_count()).is_equal(1)
	session.undo()
	assert_that(document.size).is_equal(Vector2i(320, 200))
	assert_int(document.layer_count()).is_equal(2)
	assert_int(document.get_palette().size()).is_equal(16)
	assert_str(document.get_palette().name).is_equal("Greys")
	assert_bool(document.has_target()).is_false()
	assert_int(document.get_layer(0).get_index(310, 0)).is_equal(3)
	assert_bool(document.dirty).is_false()
	session.redo()
	assert_int(document.layer_count()).is_equal(1)
	assert_that(document.get_layer(0).get_size()).is_equal(Vector2i(256, 192))


func test_converting_and_keeping_the_layers() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var hidden: Layer = document.new_layer("Hidden")
	hidden.set_pixel(0, 0, 15)
	hidden.visible = false
	document.add_layer(hidden)
	assert_str(session.convert_to_target(ZxSpectrumProfile.ID, &"screen", &"screen",
		TargetConvert.Fit.STRETCH, false)).is_empty()
	assert_int(document.layer_count()).is_equal(3)
	assert_int(session.clashes.count()).is_equal(0)
	# The box stays on the top layer; the gradient below it.
	var top: Layer = document.get_layer(1)
	assert_bool(top.is_opaque(100, 60)).is_true()
	assert_bool(top.is_opaque(10, 10)).is_false()
	assert_bool(document.get_layer(0).is_opaque(10, 10)).is_true()
	# Hidden pixels take the nearest colour: white.
	assert_array(["ffffff", "d7d7d7"]).contains([document.get_palette().get_color(hidden.get_index(0, 0)).to_html(false)])


func test_nothing_shown_is_nothing_to_convert() -> void:
	var session: EditorSession = _session()
	for layer: Layer in session.document.get_layers():
		layer.visible = false
	assert_str(session.convert_to_target(ZxSpectrumProfile.ID, &"screen", &"screen",
		TargetConvert.Fit.STRETCH, true)).is_equal("No layer is shown: there is nothing to convert.")
	assert_str(session.convert_to_target(&"nowhere", &"screen", &"screen",
		TargetConvert.Fit.STRETCH, true)).is_equal("PixelForge does not know that target.")


# Interface ---------------------------------------------------------------------------

func test_choosing_a_target_offers_to_convert() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	var dialog: ConvertTargetDialog = screen.find_child("ConvertTarget", true, false) as ConvertTargetDialog
	screen.choose_target(ZxSpectrumProfile.ID, &"screen", &"screen")
	assert_bool(dialog.visible).is_true()
	assert_str((dialog.find_child("Question", true, false) as Label).text) \
		.is_equal("Convert the picture to ZX Spectrum, Screen?")
	assert_bool((dialog.find_child("Fit", true, false) as Control).visible).is_true()
	# One layer: nothing to flatten.
	assert_bool((dialog.find_child("Layers", true, false) as Control).visible).is_false()
	# Another size: the target alone cannot be set.
	assert_bool(dialog.is_target_only_allowed()).is_false()
	dialog.set_fit(TargetConvert.Fit.CROP)
	assert_object(dialog.find_child("Dithering", true, false)).is_not_null()
	dialog.set_dithering(ColorMapper.Dithering.ORDERED)
	var asked: Array[int] = []
	var prepared: Array[bool] = []
	dialog.convert_requested.connect(func(_fit: TargetConvert.Fit, _flatten: bool, dithering: ColorMapper.Dithering,
			prepare: bool) -> void:
		asked.append(dithering)
		prepared.append(prepare))
	dialog.confirmed.emit()
	assert_array(asked).is_equal([ColorMapper.Dithering.ORDERED])
	assert_array(prepared).is_equal([true])
	assert_int(session.clashes.count()).is_equal(0)
	assert_that(session.document.size).is_equal(Vector2i(256, 192))
	assert_str(TargetCheck.target_text(session.document)).is_equal("zx_spectrum / screen / screen")
	dialog.hide()


func test_set_target_only_leaves_the_pixels() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	session.new_document(Vector2i(256, 192), null, Palette.grayscale(16))
	session.get_active_layer().set_pixel(3, 3, 9)
	var dialog: ConvertTargetDialog = screen.find_child("ConvertTarget", true, false) as ConvertTargetDialog
	screen.choose_target(ZxSpectrumProfile.ID, &"screen", &"screen")
	assert_bool(dialog.visible).is_true()
	assert_bool((dialog.find_child("Fit", true, false) as Control).visible).is_false()
	assert_bool(dialog.is_target_only_allowed()).is_true()
	dialog.custom_action.emit(ConvertTargetDialog.TARGET_ONLY)
	assert_bool(session.document.has_target()).is_true()
	assert_str(session.document.get_palette().name).is_equal("Greys")
	assert_int(session.get_active_layer().get_index(3, 3)).is_equal(9)
