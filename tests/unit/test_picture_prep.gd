extends GdUnitTestSuite
## Preparing a full-colour picture for dithering (PicturePrep): shrinking it
## smoothly, hard edges instead of soft see-through ones, contrast and saturation
## raised; and where it is used (truecolour import with dithering, Convert to
## Target with dithering).


func _checker(size: Vector2i, cell: int = 1) -> Image:
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in size.y:
		for x: int in size.x:
			@warning_ignore("integer_division")
			image.set_pixel(x, y, Color.WHITE if (x / cell + y / cell) % 2 == 0 else Color.BLACK)
	return image


func _flat(size: Vector2i, color: Color) -> Image:
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


# Shrinking -------------------------------------------------------------------------------

func test_a_fine_checker_shrinks_to_grey_not_to_one_of_its_colours() -> void:
	var small: Image = PicturePrep.downscaled(_checker(Vector2i(64, 64)), Vector2i(8, 8))
	assert_object(small.get_size()).is_equal(Vector2i(8, 8))
	for y: int in range(1, 7):
		for x: int in range(1, 7):
			var value: int = small.get_pixel(x, y).r8
			assert_int(value).override_failure_message("(%d, %d) is %d" % [x, y, value]).is_between(90, 165)


func test_shapes_keep_their_colours_when_shrunk() -> void:
	var image: Image = _flat(Vector2i(64, 32), Color.RED)
	image.fill_rect(Rect2i(32, 0, 32, 32), Color.BLUE)
	var small: Image = PicturePrep.downscaled(image, Vector2i(16, 8))
	assert_object(small.get_pixel(2, 4)).is_equal(Color.RED)
	assert_object(small.get_pixel(13, 4)).is_equal(Color.BLUE)


func test_enlarging_copies_pixels_and_the_same_size_is_kept() -> void:
	var image: Image = _checker(Vector2i(4, 4))
	var big: Image = PicturePrep.downscaled(image, Vector2i(8, 8))
	assert_object(big.get_pixel(0, 0)).is_equal(Color.WHITE)
	assert_object(big.get_pixel(1, 1)).is_equal(Color.WHITE)
	assert_object(big.get_pixel(2, 0)).is_equal(Color.BLACK)
	assert_object(PicturePrep.downscaled(image, Vector2i(4, 4)).get_data()).is_equal(image.get_data())


# Hard edges ------------------------------------------------------------------------------

func test_soft_edges_become_hard_and_take_the_shape_s_colour() -> void:
	# A red square on clear, its edge blended toward white (as anti-aliasing
	# over a white page leaves it): 200 alpha pink, 100 alpha paler.
	var image: Image = _flat(Vector2i(5, 3), Color(0, 0, 0, 0))
	image.set_pixel(0, 1, Color.RED)
	image.set_pixel(1, 1, Color(1.0, 0.6, 0.6, 200.0 / 255.0))
	image.set_pixel(2, 1, Color(1.0, 0.8, 0.8, 100.0 / 255.0))
	var hard: Image = PicturePrep.hard_edges(image)
	assert_object(hard.get_pixel(0, 1)).is_equal(Color.RED)
	assert_object(hard.get_pixel(1, 1)).is_equal(Color.RED)
	assert_float(hard.get_pixel(2, 1).a).is_equal(0.0)
	assert_float(hard.get_pixel(4, 2).a).is_equal(0.0)


func test_opaque_pixels_are_left_alone() -> void:
	var image: Image = _checker(Vector2i(6, 6))
	assert_object(PicturePrep.hard_edges(image).get_data()).is_equal(image.get_data())


# Separation ------------------------------------------------------------------------------

func test_contrast_and_saturation_rise_and_alpha_stays() -> void:
	var image: Image = _flat(Vector2i(3, 1), Color(0.75, 0.75, 0.75))
	image.set_pixel(1, 0, Color(0.25, 0.25, 0.25))
	image.set_pixel(2, 0, Color(0.6, 0.4, 0.4, 0.5))
	var boosted: Image = PicturePrep.boosted(image)
	# Light greys lighter, dark ones darker.
	assert_float(boosted.get_pixel(0, 0).r).is_greater(0.78)
	assert_float(boosted.get_pixel(1, 0).r).is_less(0.22)
	# A dull red more saturated.
	assert_float(boosted.get_pixel(2, 0).s).is_greater(Color(0.6, 0.4, 0.4).s + 0.02)
	assert_float(boosted.get_pixel(2, 0).a).is_equal_approx(0.5, 0.01)


func test_prepared_runs_every_step() -> void:
	var image: Image = _checker(Vector2i(32, 32))
	image.set_pixel(0, 0, Color(1, 1, 1, 0.3))
	var prepared: Image = PicturePrep.prepared(image, Vector2i(16, 16))
	assert_object(prepared.get_size()).is_equal(Vector2i(16, 16))
	assert_int(prepared.get_format()).is_equal(Image.FORMAT_RGBA8)
	for y: int in 16:
		for x: int in 16:
			var alpha: int = prepared.get_pixel(x, y).a8
			assert_bool(alpha == 0 or alpha == 255).is_true()


# Truecolour import -------------------------------------------------------------------------

func test_import_scales_first_and_prepares_only_with_dithering() -> void:
	var picture: Image = _flat(Vector2i(40, 20), Color(0.7, 0.5, 0.5))
	var options: PictureImport.Options = PictureImport.Options.new()
	options.scale = 0.5
	assert_object(PictureImport.source(picture, options).get_size()).is_equal(Vector2i(20, 10))
	# No dithering: the colour as it is.
	assert_object(PictureImport.source(picture, options).get_pixel(5, 5)).is_equal(Color8(179, 128, 128))
	options.dithering = ColorMapper.Dithering.ORDERED
	assert_bool(options.prepares()).is_true()
	var prepared: Color = PictureImport.source(picture, options).get_pixel(5, 5)
	assert_float(prepared.s).is_greater(Color(0.7, 0.5, 0.5).s)
	options.prepare = false
	assert_bool(options.prepares()).is_false()
	assert_object(PictureImport.source(picture, options).get_pixel(5, 5)).is_equal(Color8(179, 128, 128))
	var conversion: PictureImport.Conversion = PictureImport.convert_picture(picture, options, PackedColorArray())
	assert_object(conversion.picture.size).is_equal(Vector2i(20, 10))


func test_the_import_dialog_offers_scale_and_preparing() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(16, 12)))
	var dialog: TruecolorImportDialog = auto_free(TruecolorImportDialog.new())
	dialog.set_session(session)
	dialog.prepare(_checker(Vector2i(64, 48)), "Checker", PictureImport.Target.DOCUMENT)
	var prepare: CheckBox = dialog.find_child("Prepare", true, false) as CheckBox
	assert_bool(prepare.button_pressed).is_true()
	# Only with dithering.
	assert_bool(prepare.disabled).is_true()
	assert_bool(dialog.get_options().prepares()).is_false()
	var options: PictureImport.Options = dialog.get_options()
	options.dithering = ColorMapper.Dithering.FLOYD_STEINBERG
	options.scale = 0.25
	dialog.set_options(options)
	assert_bool(prepare.disabled).is_false()
	assert_bool(dialog.get_options().prepares()).is_true()
	assert_object(dialog.get_source().get_size()).is_equal(Vector2i(16, 12))
	assert_str((dialog.find_child("About", true, false) as Label).text).contains("16 × 12 pixels")
	assert_str(dialog.apply()).is_empty()
	assert_object(session.document.size).is_equal(Vector2i(16, 12))


# Convert to Target ------------------------------------------------------------------------

## A 2 × 2 checker of black and white at twice the Spectrum's size: halving it by
## copying pixels gives one colour; shrinking it smoothly gives grey, which
## dithering draws as a mix (on the Spectrum, of colours that average to it).
func _checker_session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(512, 384),
		Palette.new(PackedColorArray([Color.BLACK, Color.WHITE]), "BW")))
	var layer: Layer = session.get_active_layer()
	for y: int in 384:
		for x: int in 512:
			layer.set_pixel(x, y, (x + y) % 2)
	layer.mark_changed(Rect2i(0, 0, 512, 384))
	return session


## How many pixels use each entry, the most used first.
func _shares(session: EditorSession) -> Array[int]:
	var layer: Layer = session.get_active_layer()
	var counts: Dictionary[int, int] = {}
	for y: int in 192:
		for x: int in 256:
			var index: int = layer.get_index(x, y)
			counts[index] = counts.get(index, 0) + 1
	var shares: Array[int] = counts.values()
	shares.sort()
	shares.reverse()
	return shares


func test_converting_with_preparing_shrinks_smoothly_before_dithering() -> void:
	var session: EditorSession = _checker_session()
	assert_str(session.convert_to_target(ZxSpectrumProfile.ID, &"screen", &"screen", TargetConvert.Fit.STRETCH, true,
		ColorMapper.Dithering.ORDERED, true)).is_empty()
	# Grey, mixed from two colours, neither taking over.
	var shares: Array[int] = _shares(session)
	assert_int(shares.size()).override_failure_message(str(shares)).is_greater_equal(2)
	assert_int(shares[0]).override_failure_message(str(shares)).is_less(roundi(256 * 192 * 0.8))


func test_converting_without_preparing_copies_pixels() -> void:
	var session: EditorSession = _checker_session()
	assert_str(session.convert_to_target(ZxSpectrumProfile.ID, &"screen", &"screen", TargetConvert.Fit.STRETCH, true,
		ColorMapper.Dithering.ORDERED, false)).is_empty()
	# Every other pixel copied: one colour all over.
	assert_array(_shares(session)).is_equal([256 * 192])


func test_the_convert_dialog_prepares_only_with_dithering() -> void:
	var dialog: ConvertTargetDialog = auto_free(ConvertTargetDialog.new())
	var prepare: CheckBox = dialog.find_child("Prepare", true, false) as CheckBox
	assert_bool(prepare.button_pressed).is_true()
	assert_bool(prepare.disabled).is_true()
	assert_bool(dialog.get_prepare()).is_false()
	dialog.set_dithering(ColorMapper.Dithering.FLOYD_STEINBERG)
	assert_bool(prepare.disabled).is_false()
	assert_bool(dialog.get_prepare()).is_true()
	dialog.set_prepare(false)
	assert_bool(dialog.get_prepare()).is_false()
