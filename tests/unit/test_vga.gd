extends GdUnitTestSuite
## M7-22: the PC VGA profile, mode 13h. 320×200 in 256 colours of a free palette
## at 6 bits per channel, starting from "VGA mode 13h default". No cell rules:
## only the palette is checked.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("vga")


func after_test() -> void:
	AppSettings.folder = "user://"


func _mode() -> TargetMode:
	return TargetProfiles.find(VgaProfile.ID).get_mode(VgaProfile.MODE_13H)


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(VgaProfile.ID, VgaProfile.MODE_13H, VgaProfile.SCREEN)).is_empty()
	return session


## 256 colours at 8 bits, none of them on the 6-bit grid (every channel odd).
func _fine_palette() -> Palette:
	var colors: PackedColorArray = PackedColorArray()
	for at: int in 256:
		colors.append(Color8((at * 37) % 256 | 1, (at * 11 + 64) % 256 | 1, (255 - at) | 1))
	return Palette.new(colors, "Fine")


# The profile ----------------------------------------------------------------------------

func test_vga_is_built_in_on_the_pc_platform() -> void:
	var profile: TargetProfile = TargetProfiles.find(VgaProfile.ID)
	assert_object(profile).is_not_null()
	assert_str(profile.name).is_equal("PC VGA")
	assert_str(profile.platform).is_equal("PC")
	assert_array(Array(TargetProfiles.platforms())).contains_exactly(["ZX Spectrum", "C64", "Amiga", "PC"])
	assert_int(TargetProfiles.of_platform("PC").size()).is_equal(1)


func test_mode_13h_is_320_by_200_in_256_colours_at_6_bits() -> void:
	var mode: TargetMode = _mode()
	assert_str(mode.name).is_equal("Mode 13h")
	assert_int(mode.screens.size()).is_equal(1)
	assert_object(mode.screens[0].size).is_equal(Vector2i(320, 200))
	assert_float(mode.screens[0].pixel_aspect).is_equal_approx(0.83, 0.001)
	assert_int(mode.colors).is_equal(256)
	assert_int(mode.bit_depth).is_equal(6)
	assert_object(mode.fixed_palette).is_null()
	assert_array(mode.rules).is_empty()
	assert_array(mode.attribute_views).is_empty()
	assert_str(mode.start_palette.name).is_equal("VGA mode 13h default")


# Palettes -------------------------------------------------------------------------------

func test_a_new_document_starts_with_the_bios_palette() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(320, 200))
	assert_float(document.pixel_aspect).is_equal_approx(0.83, 0.001)
	var palette: Palette = document.get_palette()
	assert_int(palette.size()).is_equal(256)
	assert_int(palette.bit_depth).is_equal(6)
	assert_bool(palette.locked).is_false()
	for color: Color in palette.get_colors():
		assert_object(Palette.snap(color, 6)).is_equal(color)
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()


func test_colours_finer_than_6_bits_are_flagged_and_snapped() -> void:
	var mode: TargetMode = _mode()
	var fine: Palette = _fine_palette()
	var problems: PackedStringArray = mode.palette_problems(fine)
	assert_int(problems.size()).is_equal(1)
	assert_str(problems[0]).contains("more than 6 bits")
	var fitted: Palette = mode.fitted_palette(fine)
	assert_int(fitted.size()).is_equal(256)
	assert_int(fitted.bit_depth).is_equal(6)
	assert_object(fitted.get_color(3)).is_equal(Palette.snap(fine.get_color(3), 6))
	assert_array(Array(mode.palette_problems(fitted))).is_empty()


func test_any_index_is_allowed_and_nothing_clashes() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	for x: int in 256:
		layer.set_pixel(x, 10, x)
	layer.mark_changed(Rect2i(0, 10, 256, 1))
	assert_array(TargetCheck.clashes(session.document, _mode())).is_empty()
	assert_str(session.fix_clashes()).is_equal("Nothing to fix: no clashes.")
	var guard: StrictGuard = StrictGuard.new(session.document, layer, _mode())
	assert_bool(guard.allows(Vector2i(4, 4), 255, IndexImage.OPAQUE)).is_true()


func test_a_6_bit_palette_and_the_target_are_saved_and_read() -> void:
	var session: EditorSession = _session()
	session.document.get_palette().set_color(5, Color8(0x41, 0x82, 0xC3))
	var path: String = ProjectSettings.globalize_path(create_temp_dir("vga_file").path_join("vga.pforge"))
	assert_str(DocumentFile.write(session.document, path)).is_empty()
	var back: LoadResult = DocumentFile.read(path)
	assert_object(back.document).is_not_null()
	assert_int(back.document.get_palette().bit_depth).is_equal(6)
	assert_object(back.document.get_palette().get_color(5)).is_equal(session.document.get_palette().get_color(5))
	assert_str(TargetCheck.target_text(back.document)).is_equal("vga / 13h / screen")


# Conversion -----------------------------------------------------------------------------

func _many_colours() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(160, 100), _fine_palette()))
	var layer: Layer = session.get_active_layer()
	for y: int in 100:
		for x: int in 160:
			layer.set_pixel(x, y, (x + y * 3) % 256)
	layer.mark_changed(Rect2i(0, 0, 160, 100))
	return session


func test_a_picture_gets_a_6_bit_palette_of_its_own() -> void:
	var session: EditorSession = _many_colours()
	assert_str(session.convert_to_target(VgaProfile.ID, VgaProfile.MODE_13H, VgaProfile.SCREEN,
		TargetConvert.Fit.STRETCH, true)).is_empty()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(320, 200))
	assert_int(document.get_palette().size()).is_less_equal(256)
	assert_int(document.get_palette().bit_depth).is_equal(6)
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()


func test_a_picture_maps_and_dithers_to_the_palette_it_has() -> void:
	var session: EditorSession = _many_colours()
	assert_str(session.convert_to_target(VgaProfile.ID, VgaProfile.MODE_13H, VgaProfile.SCREEN,
		TargetConvert.Fit.STRETCH, false, ColorMapper.Dithering.ORDERED)).is_empty()
	var document: Document = session.document
	assert_int(document.get_palette().size()).is_equal(256)
	assert_int(document.get_palette().bit_depth).is_equal(6)
	assert_object(document.get_palette().get_color(7)).is_equal(Palette.snap(_fine_palette().get_color(7), 6))
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()


# Menus ----------------------------------------------------------------------------------

func test_the_new_dialog_offers_mode_13h() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	var target: OptionButton = dialog.find_child("Target", true, false) as OptionButton
	var texts: Array[String] = []
	for at: int in target.item_count:
		texts.append(target.get_item_text(at))
	assert_array(texts).contains(["PC", "PC VGA, Mode 13h — 320×200"])
	dialog.select_target(VgaProfile.ID, VgaProfile.MODE_13H, VgaProfile.SCREEN)
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(320, 200))


func test_image_target_has_a_pc_submenu() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	(screen.find_child("Image", true, false) as PopupMenu).about_to_popup.emit()
	var pc: PopupMenu = screen.target_submenu("PC")
	var texts: Array[String] = []
	for at: int in pc.item_count:
		texts.append(pc.get_item_text(at))
	assert_array(texts).contains_exactly(["Mode 13h — 320×200", "Mode X — 320×240",
		"Tweaked 400 — 320×400", "Tweaked 360 — 360×480", "Mode 12h — 640×480"])
	assert_str(str(pc.get_item_metadata(0))).is_equal("vga/13h/screen")
	assert_str(str(pc.get_item_metadata(3))).is_equal("vga/tweaked_360/screen")


# Tweaked modes (M7-23) ------------------------------------------------------------------

func test_the_tweaked_modes_have_their_sizes_and_aspects() -> void:
	var profile: TargetProfile = TargetProfiles.find(VgaProfile.ID)
	var ids: Array[StringName] = []
	for mode: TargetMode in profile.modes:
		ids.append(mode.id)
	assert_array(ids).contains_exactly([VgaProfile.MODE_13H, VgaProfile.MODE_X, VgaProfile.TWEAKED_400,
		VgaProfile.TWEAKED_360, VgaProfile.MODE_12H])
	_check_tweaked(VgaProfile.MODE_X, "Mode X", Vector2i(320, 240), 1.0)
	_check_tweaked(VgaProfile.TWEAKED_400, "Tweaked 400", Vector2i(320, 400), 1.67)
	_check_tweaked(VgaProfile.TWEAKED_360, "Tweaked 360", Vector2i(360, 480), 1.78)
	# 13h agrees with its canvas preset.
	assert_float(VgaProfile.aspect_of(Vector2i(320, 200))).is_equal_approx(0.83, 0.0001)


func _check_tweaked(mode_id: StringName, mode_name: String, size: Vector2i, aspect: float) -> void:
	var mode: TargetMode = TargetProfiles.find(VgaProfile.ID).get_mode(mode_id)
	assert_str(mode.name).is_equal(mode_name)
	assert_int(mode.screens.size()).is_equal(1)
	assert_object(mode.screens[0].size).is_equal(size)
	assert_float(mode.screens[0].pixel_aspect).is_equal_approx(aspect, 0.0001)
	assert_int(mode.colors).is_equal(256)
	assert_int(mode.bit_depth).is_equal(6)
	assert_array(mode.rules).is_empty()
	assert_str(mode.start_palette.name).is_equal("VGA mode 13h default")
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(VgaProfile.ID, mode_id, VgaProfile.SCREEN)).is_empty()
	assert_object(session.document.size).is_equal(size)
	assert_float(session.document.pixel_aspect).is_equal_approx(aspect, 0.0001)
	assert_int(session.document.get_palette().size()).is_equal(256)
	assert_array(Array(TargetCheck.problems(session.document))).is_empty()


func test_every_tweaked_canvas_shows_whole_at_zoom_1_in_a_640_by_480_area() -> void:
	# Wide pixels stretch across: 360×480 at 1.78 is 640×480 on screen, as the
	# display shows it; 320×400 at 1.67 is 533×400.
	# Mode X's square pixels fit twice over.
	var zooms: Dictionary[Vector2i, int] = {Vector2i(320, 240): 2, Vector2i(320, 400): 1, Vector2i(360, 480): 1}
	for size: Vector2i in zooms:
		var layout: CanvasLayout = CanvasLayout.new()
		layout.document_size = size
		layout.pixel_aspect = VgaProfile.aspect_of(size)
		var shown: Vector2 = Vector2(size) * layout.pixel_size()
		assert_float(shown.x).is_less_equal(641.0)
		assert_float(shown.y).is_equal(float(size.y))
		assert_int(layout.fit_zoom(Vector2(641, 481))).is_equal(zooms[size])
	var wide: CanvasLayout = CanvasLayout.new()
	wide.document_size = Vector2i(360, 480)
	wide.pixel_aspect = 1.78
	assert_float((Vector2(360, 480) * wide.pixel_size()).x).is_equal_approx(640.8, 0.01)


func test_a_picture_converts_to_the_tweaked_360_mode() -> void:
	var session: EditorSession = _many_colours()
	assert_str(session.convert_to_target(VgaProfile.ID, VgaProfile.TWEAKED_360, VgaProfile.SCREEN,
		TargetConvert.Fit.SCALE_TO_FIT, true, ColorMapper.Dithering.FLOYD_STEINBERG)).is_empty()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(360, 480))
	assert_float(document.pixel_aspect).is_equal_approx(1.78, 0.0001)
	assert_int(document.get_palette().bit_depth).is_equal(6)
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_str(TargetCheck.target_text(document)).is_equal("vga / tweaked_360 / screen")


# Mode 12h (M7-24) -----------------------------------------------------------------------

func _mode_12h() -> TargetMode:
	return TargetProfiles.find(VgaProfile.ID).get_mode(VgaProfile.MODE_12H)


func _session_12h() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(VgaProfile.ID, VgaProfile.MODE_12H, VgaProfile.SCREEN)).is_empty()
	return session


func test_mode_12h_is_640_by_480_in_16_colours_at_6_bits() -> void:
	var mode: TargetMode = _mode_12h()
	assert_str(mode.name).is_equal("Mode 12h")
	assert_object(mode.screens[0].size).is_equal(Vector2i(640, 480))
	assert_float(mode.screens[0].pixel_aspect).is_equal_approx(1.0, 0.0001)
	assert_int(mode.colors).is_equal(16)
	assert_int(mode.bit_depth).is_equal(6)
	assert_object(mode.fixed_palette).is_null()
	assert_int(mode.rules.size()).is_equal(1)
	assert_int((mode.rules[0] as IndexLimitRule).count).is_equal(16)
	assert_str(mode.start_palette.name).is_equal("EGA default")


func test_a_12h_document_starts_with_the_ega_colours_unlocked() -> void:
	var session: EditorSession = _session_12h()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(640, 480))
	var palette: Palette = document.get_palette()
	var ega: Palette = BuiltinPalettes.make(&"ega")
	assert_int(palette.size()).is_equal(16)
	assert_int(palette.bit_depth).is_equal(6)
	assert_bool(palette.locked).is_false()
	for at: int in 16:
		assert_object(palette.get_color(at)).is_equal(ega.get_color(at))
	assert_object(palette.get_color(6)).is_equal(Color8(0xAA, 0x55, 0x00))
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, _mode_12h())).is_empty()


func test_12h_palettes_have_16_entries_at_6_bits() -> void:
	var mode: TargetMode = _mode_12h()
	var problems: PackedStringArray = mode.palette_problems(_fine_palette())
	assert_str(problems[0]).is_equal("The palette has 256 entries; Mode 12h shows 16.")
	assert_str(problems[1]).contains("more than 6 bits")
	var fitted: Palette = mode.fitted_palette(_fine_palette())
	assert_int(fitted.size()).is_equal(16)
	assert_int(fitted.bit_depth).is_equal(6)
	assert_array(Array(mode.palette_problems(fitted))).is_empty()


func test_entries_past_15_clash_and_are_fixed() -> void:
	var session: EditorSession = _session_12h()
	var mode: TargetMode = _mode_12h()
	# 32 entries again (the EGA 16 twice), then entry 20 painted in a run of 4.
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	colors.append_array(colors.duplicate())
	session.document.get_palette().set_colors(colors)
	var layer: Layer = session.get_active_layer()
	for x: int in range(100, 104):
		layer.set_pixel(x, 50, 20)
	layer.mark_changed(Rect2i(100, 50, 4, 1))
	var clashes: Array[TargetClash] = TargetCheck.clashes(session.document, mode)
	assert_int(clashes.size()).is_equal(1)
	assert_object(clashes[0].rect).is_equal(Rect2i(100, 50, 4, 1))
	assert_str(clashes[0].message).is_equal("Uses entries past the first 16.")
	assert_str(session.fix_clashes()).is_empty()
	assert_array(TargetCheck.clashes(session.document, mode)).is_empty()
	# Entry 20 is entry 4's colour: the fix uses entry 4.
	assert_int(layer.get_index(101, 50)).is_equal(4)


func test_strict_mode_refuses_entries_past_15() -> void:
	var session: EditorSession = _session_12h()
	var guard: StrictGuard = StrictGuard.new(session.document, session.get_active_layer(), _mode_12h())
	var told: Array[String] = []
	guard.refused.connect(func(message: String) -> void: told.append(message))
	assert_bool(guard.allows(Vector2i(4, 4), 15, IndexImage.OPAQUE)).is_true()
	assert_bool(guard.allows(Vector2i(4, 5), 16, IndexImage.OPAQUE)).is_false()
	assert_array(told).contains_exactly(["Uses entries past the first 16."])


func test_a_picture_converts_to_12h_with_16_colours_of_its_own() -> void:
	var session: EditorSession = _many_colours()
	assert_str(session.convert_to_target(VgaProfile.ID, VgaProfile.MODE_12H, VgaProfile.SCREEN,
		TargetConvert.Fit.STRETCH, true, ColorMapper.Dithering.ORDERED)).is_empty()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(640, 480))
	assert_int(document.get_palette().size()).is_less_equal(16)
	assert_int(document.get_palette().bit_depth).is_equal(6)
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, _mode_12h())).is_empty()


func test_an_ega_palette_is_kept_when_converting_to_12h() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(64, 48), BuiltinPalettes.make(&"ega")))
	var layer: Layer = session.get_active_layer()
	for x: int in 64:
		layer.set_pixel(x, 0, x % 16)
	layer.mark_changed(Rect2i(0, 0, 64, 1))
	assert_str(session.convert_to_target(VgaProfile.ID, VgaProfile.MODE_12H, VgaProfile.SCREEN,
		TargetConvert.Fit.STRETCH, false)).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_str(palette.name).is_equal("EGA default")
	assert_bool(palette.locked).is_false()
	assert_int(palette.size()).is_equal(16)
	assert_int(session.get_active_layer().get_index(50, 0)).is_equal(5)
