extends GdUnitTestSuite
## M7-06: the ZX Spectrum profile. 256×192, 8×8 cells of one ink and one paper
## with a shared BRIGHT bit, in the machine's colours (entries 0-7 normal, 8-15
## bright, black in both halves). Image > Target sets it on an open document.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("zx_spectrum")


func after_test() -> void:
	AppSettings.folder = "user://"


func _picture(size: Vector2i) -> Image:
	return Image.create_empty(size.x, size.y, false, IndexImage.FORMAT)


func _put(picture: Image, rect: Rect2i, index: int) -> void:
	picture.fill_rect(rect, IndexImage.encode(index, IndexImage.OPAQUE))


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


# Profile ----------------------------------------------------------------------------

func test_the_spectrum_is_built_in() -> void:
	var profile: TargetProfile = TargetProfiles.find(ZxSpectrumProfile.ID)
	assert_object(profile).is_not_null()
	assert_str(profile.name).is_equal("ZX Spectrum")
	var mode: TargetMode = profile.get_mode(&"screen")
	assert_object(mode.get_screen(&"screen").size).is_equal(Vector2i(256, 192))
	assert_float(mode.get_screen(&"screen").pixel_aspect).is_equal(1.0)
	assert_str(profile.describe(mode, mode.screens[0])).is_equal("ZX Spectrum, Screen")
	assert_array(mode.attribute_views).is_not_empty()


func test_its_palette_is_the_machine_s_own() -> void:
	var palette: Palette = TargetProfiles.find(ZxSpectrumProfile.ID).get_mode(&"screen").starting_palette()
	assert_int(palette.size()).is_equal(16)
	assert_bool(palette.locked).is_true()
	assert_str(palette.get_color(1).to_html(false)).is_equal("0000d7")
	assert_str(palette.get_color(2).to_html(false)).is_equal("d70000")
	assert_str(palette.get_color(9).to_html(false)).is_equal("0000ff")
	assert_str(palette.get_color(8).to_html(false)).is_equal("000000")
	assert_str(palette.get_color(15).to_html(false)).is_equal("ffffff")


func test_a_new_document_suits_the_spectrum() -> void:
	var document: Document = TargetProfiles.find(ZxSpectrumProfile.ID).make_document(&"screen", &"screen")
	assert_object(document.size).is_equal(Vector2i(256, 192))
	assert_str(TargetCheck.target_text(document)).is_equal("zx_spectrum / screen / screen")
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, TargetProfiles.choice_of(document).mode)).is_empty()


# Rule -------------------------------------------------------------------------------

func test_a_cell_has_one_ink_one_paper_and_one_bright_bit() -> void:
	var rule: SpectrumCellRule = SpectrumCellRule.new()
	assert_str(rule.cell_problem(PackedByteArray([0, 2]), 0)).is_empty()
	assert_str(rule.cell_problem(PackedByteArray([9, 10]), 0)).is_empty()
	assert_str(rule.cell_problem(PackedByteArray([7]), 0)).is_empty()
	assert_str(rule.cell_problem(PackedByteArray([1, 2, 0]), 0)).is_equal("Cell: 3 colours, 2 allowed.")
	assert_str(rule.cell_problem(PackedByteArray([1, 10]), 0)).is_equal("Cell: bright and normal mixed.")
	# Black is one colour in both halves, and goes with either.
	assert_str(rule.cell_problem(PackedByteArray([0, 8]), 0)).is_empty()
	assert_str(rule.cell_problem(PackedByteArray([0, 8, 10]), 0)).is_empty()
	assert_str(rule.cell_problem(PackedByteArray([8, 2]), 0)).is_empty()


func test_clashes_are_found_per_cell() -> void:
	var rule: SpectrumCellRule = SpectrumCellRule.new()
	var picture: Image = _picture(Vector2i(32, 8))
	_put(picture, Rect2i(0, 0, 4, 8), 2)
	_put(picture, Rect2i(4, 0, 4, 8), 10)
	_put(picture, Rect2i(8, 0, 2, 2), 9)
	_put(picture, Rect2i(16, 0, 2, 2), 8)
	_put(picture, Rect2i(18, 0, 2, 2), 3)
	var clashes: Array[TargetClash] = rule.check(picture, 0, Rect2i(0, 0, 32, 8))
	assert_int(clashes.size()).is_equal(1)
	assert_object(clashes[0].rect).is_equal(Rect2i(0, 0, 8, 8))
	assert_str(clashes[0].message).is_equal("Cell: bright and normal mixed.")


func test_the_fix_takes_the_half_most_pixels_show() -> void:
	var rule: SpectrumCellRule = SpectrumCellRule.new()
	var colors: PackedColorArray = BuiltinPalettes.make(&"zx_spectrum").get_colors()
	var picture: Image = _picture(Vector2i(8, 8))
	_put(picture, Rect2i(0, 0, 8, 4), 10)
	_put(picture, Rect2i(0, 4, 8, 1), 2)
	_put(picture, Rect2i(0, 5, 8, 3), 0)
	assert_int(rule.fix(picture, colors, 0, Rect2i(0, 0, 8, 8))).is_equal(1)
	# Bright red wins: the normal red goes bright; black stays as it is.
	assert_int(IndexImage.get_index(picture, 3, 4)).is_equal(10)
	assert_int(IndexImage.get_index(picture, 3, 6)).is_equal(0)
	assert_array(rule.check(picture, 0, Rect2i(0, 0, 8, 8))).is_empty()


func test_the_fix_mends_any_cell() -> void:
	var rule: SpectrumCellRule = SpectrumCellRule.new()
	var colors: PackedColorArray = BuiltinPalettes.make(&"zx_spectrum").get_colors()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 11
	var picture: Image = _picture(Vector2i(64, 64))
	for y: int in 64:
		for x: int in 64:
			if random.randi_range(0, 4) > 0:
				picture.set_pixel(x, y, IndexImage.encode(random.randi_range(0, 15), IndexImage.OPAQUE))
	var whole: Rect2i = Rect2i(0, 0, 64, 64)
	assert_int(rule.check(picture, 0, whole).size()).is_equal(64)
	assert_int(rule.fix(picture, colors, 0, whole)).is_equal(64)
	assert_array(rule.check(picture, 0, whole)).is_empty()


func test_strict_mode_judges_by_the_spectrum_rule() -> void:
	var rule: SpectrumCellRule = SpectrumCellRule.new()
	var size: Vector2i = Vector2i(16, 8)
	var shown: Dictionary[Vector2i, int] = {}
	var at: Callable = func(x: int, y: int) -> int: return shown.get(Vector2i(x, y), 0)
	var judge: RuleJudge = rule.judge(at, size, 0)
	assert_str(judge.refusal(Vector2i(1, 1), 2)).is_empty()
	judge.wrote(Vector2i(1, 1), 0, 2)
	shown[Vector2i(1, 1)] = 2
	assert_str(judge.refusal(Vector2i(2, 2), 10)).is_equal("Cell: 3 colours, 2 allowed.")
	assert_str(judge.refusal(Vector2i(1, 1), 10)).is_empty()
	assert_str(judge.refusal(Vector2i(2, 2), 8)).is_empty()
	# Random writes: the judge agrees with checking each one.
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	for step: int in 1500:
		var pixel: Vector2i = Vector2i(random.randi_range(0, size.x - 1), random.randi_range(0, size.y - 1))
		var index: int = random.randi_range(0, 15)
		var expected: String = rule.refusal(at, size, 0, pixel, index)
		assert_str(judge.refusal(pixel, index)).is_equal(expected)
		var forced: bool = random.randi_range(0, 9) == 0
		if expected.is_empty() or forced:
			var old: int = at.call(pixel.x, pixel.y)
			shown[pixel] = index
			if forced:
				judge.forget()
			else:
				judge.wrote(pixel, old, index)


# Editor -----------------------------------------------------------------------------

func test_painting_a_spectrum_screen() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	var layer: Layer = session.get_active_layer()
	layer.set_pixel(1, 1, 2)
	layer.set_pixel(2, 2, 10)
	layer.mark_changed(Rect2i(0, 0, 8, 8))
	assert_str(session.clashes.clash_at(Vector2i(0, 0)).message).is_equal("Cell: 3 colours, 2 allowed.")
	assert_str(session.fix_clashes()).is_empty()
	assert_int(session.clashes.count()).is_equal(0)
	# Strict mode refuses mixing the halves.
	session.strict = true
	session.document.primary_index = 9
	session.tools.select(&"pencil")
	session.press(Vector2i(20, 3), Tool.Ink.PRIMARY)
	session.release(Vector2i(20, 3), Tool.Ink.PRIMARY)
	session.document.primary_index = 4
	session.press(Vector2i(21, 3), Tool.Ink.PRIMARY)
	session.release(Vector2i(21, 3), Tool.Ink.PRIMARY)
	assert_int(layer.get_index(20, 3)).is_equal(9)
	assert_bool(layer.is_opaque(21, 3)).is_false()


func test_the_target_menu_sets_and_clears_the_target() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	var image: PopupMenu = screen.find_child("Image", true, false) as PopupMenu
	var targets: PopupMenu = screen.find_child("Target", true, false) as PopupMenu
	image.about_to_popup.emit()
	assert_str(targets.get_item_text(0)).is_equal("None")
	assert_bool(targets.is_item_checked(0)).is_true()
	# A submenu per platform, in the order of the profiles.
	var texts: Array[String] = []
	for at: int in targets.item_count:
		texts.append(targets.get_item_text(at))
	assert_array(texts).contains_exactly(["None", "ZX Spectrum", "C64", "Amiga", "PC"])
	var spectrum: PopupMenu = screen.target_submenu("ZX Spectrum")
	assert_str(spectrum.get_item_text(0)).is_equal("Screen — 256×192")
	# The canvas must have the screen's size.
	spectrum.index_pressed.emit(0)
	assert_bool(session.document.has_target()).is_false()
	session.new_document(Vector2i(256, 192), null, BuiltinPalettes.make(&"zx_spectrum"))
	spectrum.index_pressed.emit(0)
	assert_str(TargetCheck.target_text(session.document)).is_equal("zx_spectrum / screen / screen")
	image.about_to_popup.emit()
	assert_bool(screen.target_submenu("ZX Spectrum").is_item_checked(0)).is_true()
	assert_str(targets.get_item_text(1)).is_equal("• ZX Spectrum")
	assert_bool(targets.is_item_checked(0)).is_false()
	assert_bool(image.is_item_disabled(image.get_item_index(MainScreen.ImageItem.STRICT))).is_false()
	targets.index_pressed.emit(0)
	assert_bool(session.document.has_target()).is_false()
	session.undo_stack.undo()
	assert_bool(session.document.has_target()).is_true()
