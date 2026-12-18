extends GdUnitTestSuite
## Selective checkerboard dithering (ColorMapper.Dithering.CHECKERBOARD): a colour
## between two near entries becomes a checkerboard of them (their 50 % mix);
## colours close to an entry, colours only far-apart entries could mix, and
## pixels at edges stay solid.

## Two greys 0.1 apart in OKLab lightness, and far-off black and white.
var _palette: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE,
	Oklab.to_color(Vector3(0.5, 0.0, 0.0)), Oklab.to_color(Vector3(0.6, 0.0, 0.0))])


func _flat(size: Vector2i, color: Color) -> Image:
	var image: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image


func _index(picture: Image, x: int, y: int) -> int:
	return IndexImage.get_index(picture, x, y)


func _middle() -> Color:
	return Oklab.to_color(Vector3(0.55, 0.0, 0.0))


func test_a_colour_between_two_near_entries_is_their_checkerboard() -> void:
	var mapped: Image = ColorMapper.new(_palette).map(_flat(Vector2i(6, 4), _middle()),
		ColorMapper.Dithering.CHECKERBOARD)
	for y: int in 4:
		for x: int in 6:
			# The darker grey where x + y is even.
			assert_int(_index(mapped, x, y)).is_equal(2 if (x + y) % 2 == 0 else 3)


func test_entries_and_colours_close_to_them_stay_solid() -> void:
	var mapper: ColorMapper = ColorMapper.new(_palette)
	for color: Color in [_palette[2], Oklab.to_color(Vector3(0.51, 0.0, 0.0))]:
		var mapped: Image = mapper.map(_flat(Vector2i(4, 4), color), ColorMapper.Dithering.CHECKERBOARD)
		for y: int in 4:
			for x: int in 4:
				assert_int(_index(mapped, x, y)).is_equal(2)


func test_far_apart_entries_are_not_mixed() -> void:
	# Mid grey with only black and white: no checkerboard of them, the nearest.
	var mapper: ColorMapper = ColorMapper.new(PackedColorArray([Color.BLACK, Color.WHITE]))
	var mapped: Image = mapper.map(_flat(Vector2i(4, 4), Color(0.5, 0.5, 0.5)), ColorMapper.Dithering.CHECKERBOARD)
	var first: int = _index(mapped, 0, 0)
	for y: int in 4:
		for x: int in 4:
			assert_int(_index(mapped, x, y)).is_equal(first)


func test_a_gradient_gets_three_looks_between_two_entries() -> void:
	var image: Image = Image.create_empty(41, 2, false, Image.FORMAT_RGBA8)
	for x: int in 41:
		var color: Color = Oklab.to_color(Vector3(0.5 + 0.1 * x / 40.0, 0.0, 0.0))
		image.set_pixel(x, 0, color)
		image.set_pixel(x, 1, color)
	var mapped: Image = ColorMapper.new(_palette).map(image, ColorMapper.Dithering.CHECKERBOARD)
	# Solid dark grey, then the checkerboard, then solid light grey.
	assert_int(_index(mapped, 0, 0)).is_equal(2)
	assert_int(_index(mapped, 1, 0)).is_equal(2)
	assert_int(_index(mapped, 20, 0)).is_equal(2)
	assert_int(_index(mapped, 21, 0)).is_equal(3)
	assert_int(_index(mapped, 20, 1)).is_equal(3)
	assert_int(_index(mapped, 40, 0)).is_equal(3)
	assert_int(_index(mapped, 39, 1)).is_equal(3)


func test_edges_stay_crisp() -> void:
	# A mid-grey square on white, with a see-through corner: its border pixels
	# take the nearest entry, its inside is checkered.
	var image: Image = _flat(Vector2i(10, 10), Color.WHITE)
	image.fill_rect(Rect2i(2, 2, 6, 6), _middle())
	image.set_pixel(0, 0, Color(0, 0, 0, 0))
	var mapper: ColorMapper = ColorMapper.new(_palette)
	var nearest: int = mapper.nearest(_middle())
	var mapped: Image = mapper.map(image, ColorMapper.Dithering.CHECKERBOARD)
	for at: int in range(2, 8):
		for edge: Vector2i in [Vector2i(at, 2), Vector2i(at, 7), Vector2i(2, at), Vector2i(7, at)]:
			assert_int(_index(mapped, edge.x, edge.y)).override_failure_message(str(edge)).is_equal(nearest)
	assert_int(_index(mapped, 4, 4)).is_equal(2)
	assert_int(_index(mapped, 5, 4)).is_equal(3)
	assert_int(_index(mapped, 1, 1)).is_equal(1)
	var mask: PackedByteArray = mapper.edge_mask(image.get_data(), Vector2i(10, 10))
	assert_int(mask[0 * 10 + 1]).is_equal(1)
	assert_int(mask[5 * 10 + 5]).is_equal(0)
	assert_int(mask[0]).is_equal(0)


func test_the_dialogs_offer_it_third() -> void:
	assert_str(ColorMapper.DITHERING_NAMES[ColorMapper.Dithering.CHECKERBOARD]).is_equal("Checkerboard (selective)")
	var dialog: ConvertTargetDialog = auto_free(ConvertTargetDialog.new())
	var choice: OptionButton = dialog.find_child("Dithering", true, false) as OptionButton
	assert_int(choice.item_count).is_equal(4)
	dialog.set_dithering(ColorMapper.Dithering.CHECKERBOARD)
	assert_int(dialog.get_dithering()).is_equal(ColorMapper.Dithering.CHECKERBOARD)
	assert_bool(dialog.get_prepare()).is_true()


func test_a_c64_cell_checkers_between_its_two_greys() -> void:
	# A flat colour between the C64's grey and light grey: each 8×8 cell takes
	# those two and checkers them; nothing clashes.
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(C64Profile.ID, &"hires", &"screen")).is_empty()
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	var grey: int = colors.find(Color8(0x6C, 0x6C, 0x6C))
	var light: int = colors.find(Color8(0x95, 0x95, 0x95))
	assert_int(grey).is_greater_equal(0)
	assert_int(light).is_greater_equal(0)
	var middle: Color = Oklab.mix(colors[grey], colors[light], 0.5)
	var picture: Image = _flat(session.document.size, middle)
	var mode: TargetMode = session.target_choice().mode
	var converted: Image = mode.convert(picture, session.document.get_palette(), 0, ColorMapper.Dithering.CHECKERBOARD)
	assert_int(_index(converted, 10, 10)).is_equal(grey)
	assert_int(_index(converted, 11, 10)).is_equal(light)
	assert_int(_index(converted, 11, 11)).is_equal(grey)
	var document: Document = session.document
	document.get_layer(0).set_image(converted)
	assert_array(TargetCheck.clashes(document, mode)).is_empty()
