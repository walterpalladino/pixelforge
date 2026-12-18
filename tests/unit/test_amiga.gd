extends GdUnitTestSuite
## M7-15: the Amiga (OCS). LowRes and LowRes Interlaced (5 planes, 32 colours),
## HiRes and HiRes Interlaced (4 planes, 16 colours), each PAL or NTSC; a free
## palette at 4 bits per channel; entries past 2^planes break the mode.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("amiga")


func after_test() -> void:
	AppSettings.folder = "user://"


func _profile() -> TargetProfile:
	return TargetProfiles.find(AmigaProfile.ID)


func _mode(mode_id: StringName) -> TargetMode:
	return _profile().get_mode(mode_id)


func _session(mode_id: StringName, screen_id: StringName) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(AmigaProfile.ID, mode_id, screen_id)).is_empty()
	return session


# The profile --------------------------------------------------------------------------

func test_the_amiga_is_built_in() -> void:
	var profile: TargetProfile = _profile()
	assert_object(profile).is_not_null()
	assert_str(profile.name).is_equal("Amiga OCS")
	assert_str(profile.platform).is_equal("Amiga")
	assert_str(String(profile.id)).is_equal("amiga_ocs")
	var ids: Array[String] = []
	for mode: TargetMode in profile.modes:
		ids.append(String(mode.id))
	assert_array(ids).contains_exactly(["lowres", "lowres_laced", "hires", "hires_laced", "ehb", "ehb_laced", "ham", "ham_laced"])
	assert_str(String(profile.exporters[0].id)).is_equal("amiga_ilbm")


func test_every_mode_has_its_pal_and_ntsc_screens() -> void:
	_check_mode(&"lowres", Vector2i(320, 256), 1.07, Vector2i(320, 200), 0.83, 32)
	_check_mode(&"lowres_laced", Vector2i(320, 512), 2.14, Vector2i(320, 400), 1.66, 32)
	_check_mode(&"hires", Vector2i(640, 256), 0.54, Vector2i(640, 200), 0.42, 16)
	_check_mode(&"hires_laced", Vector2i(640, 512), 1.07, Vector2i(640, 400), 0.83, 16)
	assert_str(_profile().describe(_mode(&"lowres"), _mode(&"lowres").screens[0])).is_equal("Amiga OCS, LowRes (PAL)")


func _check_mode(mode_id: StringName, pal_size: Vector2i, pal_aspect: float, ntsc_size: Vector2i,
		ntsc_aspect: float, colors: int) -> void:
	var mode: TargetMode = _mode(mode_id)
	var pal: TargetScreen = mode.screens[0]
	var ntsc: TargetScreen = mode.screens[1]
	assert_str(String(pal.id)).is_equal("pal")
	assert_str(String(ntsc.id)).is_equal("ntsc")
	assert_object(pal.size).is_equal(pal_size)
	assert_float(pal.pixel_aspect).is_equal_approx(pal_aspect, 0.011)
	assert_object(ntsc.size).is_equal(ntsc_size)
	assert_float(ntsc.pixel_aspect).is_equal_approx(ntsc_aspect, 0.011)
	assert_int(mode.colors).is_equal(colors)
	assert_int(mode.bit_depth).is_equal(4)
	assert_object(mode.fixed_palette).is_null()
	# Bitplanes, then each plane (M7-19).
	assert_int(mode.attribute_views.size()).is_equal(AmigaIlbmFormat.planes_of(mode) + 1)
	assert_int((mode.rules[0] as IndexLimitRule).count).is_equal(colors)


func test_the_amiga_sizes_match_the_canvas_presets() -> void:
	# The presets the Amiga had before its profile: PAL lowres, (NTSC) hires interlaced, NTSC lowres.
	var screens: Array[TargetScreen] = [_mode(&"lowres").screens[0], _mode(&"hires_laced").screens[1],
		_mode(&"lowres").screens[1]]
	var presets: Array[StringName] = [&"amiga_pal_lowres", &"amiga_hires_laced", &"vga_13h"]
	for at: int in screens.size():
		var preset: CanvasPreset = null
		for each: CanvasPreset in CanvasPreset.all():
			if each.id == presets[at]:
				preset = each
		assert_object(preset.size).is_equal(screens[at].size)
		assert_float(preset.pixel_aspect).is_equal_approx(screens[at].pixel_aspect, 0.001)


# Palettes -----------------------------------------------------------------------------

func test_a_new_document_starts_with_dawnbringer_colours_at_4_bits() -> void:
	_check_new_document(&"lowres", 32)
	_check_new_document(&"hires", 16)


func _check_new_document(mode_id: StringName, colors: int) -> void:
	var session: EditorSession = _session(mode_id, &"pal")
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_equal(colors)
	assert_int(palette.bit_depth).is_equal(4)
	assert_bool(palette.locked).is_false()
	var distinct: Dictionary[Color, bool] = {}
	for color: Color in palette.get_colors():
		assert_object(Palette.snap(color, 4)).is_equal(color)
		distinct[color] = true
	assert_int(distinct.size()).is_equal(colors)
	assert_array(Array(TargetCheck.problems(session.document))).is_empty()
	assert_array(TargetCheck.clashes(session.document, _mode(mode_id))).is_empty()


func test_palettes_need_4_bits_and_no_more_entries_than_the_planes_give() -> void:
	var mode: TargetMode = _mode(&"hires")
	var wide: Palette = Palette.grayscale(32)
	var problems: PackedStringArray = mode.palette_problems(wide)
	assert_str(problems[0]).is_equal("The palette has 32 entries; HiRes shows 16.")
	assert_str(problems[1]).contains("more than 4 bits")
	var fitted: Palette = mode.fitted_palette(wide)
	assert_int(fitted.size()).is_equal(16)
	assert_int(fitted.bit_depth).is_equal(4)
	assert_array(Array(mode.palette_problems(fitted))).is_empty()


# The rule -----------------------------------------------------------------------------

func test_entries_past_the_planes_clash_and_are_fixed() -> void:
	var mode: TargetMode = _mode(&"hires")
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(640, 200),
		mode.fitted_palette(Palette.grayscale(16))))
	assert_str(session.set_target(AmigaProfile.ID, &"hires", &"ntsc")).is_empty()
	# A palette of 32 again, then entry 20 painted in a run of 5.
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	colors.append_array(Palette.grayscale(16).get_colors())
	session.document.get_palette().set_colors(colors)
	var layer: Layer = session.get_active_layer()
	for x: int in range(10, 15):
		layer.set_pixel(x, 7, 20)
	layer.mark_changed(Rect2i(10, 7, 5, 1))
	var clashes: Array[TargetClash] = TargetCheck.clashes(session.document, mode)
	assert_int(clashes.size()).is_equal(1)
	assert_object(clashes[0].rect).is_equal(Rect2i(10, 7, 5, 1))
	assert_str(clashes[0].message).is_equal("Uses entries past the first 16.")
	assert_str(session.fix_clashes()).is_empty()
	assert_array(TargetCheck.clashes(session.document, mode)).is_empty()
	assert_int(layer.get_index(12, 7)).is_less(16)


func test_strict_mode_refuses_entries_past_the_planes() -> void:
	var session: EditorSession = _session(&"lowres", &"pal")
	var guard: StrictGuard = StrictGuard.new(session.document, session.get_active_layer(), _mode(&"lowres"))
	var told: Array[String] = []
	guard.refused.connect(func(message: String) -> void: told.append(message))
	assert_bool(guard.allows(Vector2i(4, 4), 31, IndexImage.OPAQUE)).is_true()
	assert_bool(guard.allows(Vector2i(4, 5), 32, IndexImage.OPAQUE)).is_false()
	assert_array(told).contains_exactly(["Uses entries past the first 32."])


# Conversion -----------------------------------------------------------------------------

func test_a_picture_of_many_colours_gets_a_palette_of_its_own() -> void:
	# 64 greys at 8 bits, every one shown: LowRes chooses 32 colours for them.
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(320, 256), Palette.grayscale(64)))
	var layer: Layer = session.get_active_layer()
	for y: int in 256:
		for x: int in 320:
			layer.set_pixel(x, y, x / 5)
	layer.mark_changed(Rect2i(0, 0, 320, 256))
	assert_str(session.convert_to_target(AmigaProfile.ID, &"lowres", &"pal", TargetConvert.Fit.STRETCH, true)).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_less_equal(32)
	assert_int(palette.bit_depth).is_equal(4)
	assert_array(Array(TargetCheck.problems(session.document))).is_empty()
	assert_array(TargetCheck.clashes(session.document, _mode(&"lowres"))).is_empty()
	# Not just the first 32 greys (all dark): white is still there.
	assert_bool(palette.get_colors().has(Color.WHITE)).is_true()
	var right: Color = palette.get_color(session.get_active_layer().get_index(319, 100))
	assert_float(right.r).is_greater(0.9)


func test_a_palette_that_fits_is_kept() -> void:
	var colors: PackedColorArray = PackedColorArray()
	for at: int in 16:
		colors.append(Color8(at * 16 + 3, 255 - at * 16, 128))
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(640, 200), Palette.new(colors, "Mine")))
	var layer: Layer = session.get_active_layer()
	for x: int in 640:
		layer.set_pixel(x, 0, x % 16)
	layer.mark_changed(Rect2i(0, 0, 640, 1))
	assert_str(session.convert_to_target(AmigaProfile.ID, &"hires", &"ntsc", TargetConvert.Fit.STRETCH, false)).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_str(palette.name).is_equal("Mine")
	assert_int(palette.size()).is_equal(16)
	for at: int in 16:
		assert_object(palette.get_color(at)).is_equal(Palette.snap(colors[at], 4))
	assert_int(session.get_active_layer().get_index(5, 0)).is_equal(5)


# Menus ----------------------------------------------------------------------------------

func test_the_new_dialog_offers_every_amiga_screen() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	var target: OptionButton = dialog.find_child("Target", true, false) as OptionButton
	var texts: Array[String] = []
	for at: int in target.item_count:
		texts.append(target.get_item_text(at))
	assert_array(texts).contains([
		"Amiga OCS, LowRes (PAL) — 320×256", "Amiga OCS, LowRes (NTSC) — 320×200",
		"Amiga OCS, LowRes Interlaced (PAL) — 320×512", "Amiga OCS, LowRes Interlaced (NTSC) — 320×400",
		"Amiga OCS, HiRes (PAL) — 640×256", "Amiga OCS, HiRes (NTSC) — 640×200",
		"Amiga OCS, HiRes Interlaced (PAL) — 640×512", "Amiga OCS, HiRes Interlaced (NTSC) — 640×400"])
	dialog.select_target(AmigaProfile.ID, &"hires_laced", &"pal")
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(640, 512))


func test_image_target_has_an_amiga_submenu_with_both_chip_sets() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	(screen.find_child("Image", true, false) as PopupMenu).about_to_popup.emit()
	var amiga: PopupMenu = screen.target_submenu("Amiga")
	var texts: Array[String] = []
	for at: int in amiga.item_count:
		texts.append(amiga.get_item_text(at))
	# Two profiles: each under a heading of its name.
	assert_array(texts).contains_exactly([
		"Amiga OCS",
		"LowRes (PAL) — 320×256", "LowRes (NTSC) — 320×200",
		"LowRes Interlaced (PAL) — 320×512", "LowRes Interlaced (NTSC) — 320×400",
		"HiRes (PAL) — 640×256", "HiRes (NTSC) — 640×200",
		"HiRes Interlaced (PAL) — 640×512", "HiRes Interlaced (NTSC) — 640×400",
		"Extra Half-Brite (PAL) — 320×256", "Extra Half-Brite (NTSC) — 320×200",
		"Extra Half-Brite Interlaced (PAL) — 320×512", "Extra Half-Brite Interlaced (NTSC) — 320×400",
		"HAM (PAL) — 320×256", "HAM (NTSC) — 320×200",
		"HAM Interlaced (PAL) — 320×512", "HAM Interlaced (NTSC) — 320×400",
		"Amiga ECS",
		"Super-HiRes (PAL) — 1280×256", "Super-HiRes (NTSC) — 1280×200",
		"Super-HiRes Interlaced (PAL) — 1280×512", "Super-HiRes Interlaced (NTSC) — 1280×400"])
	assert_bool(amiga.is_item_separator(0)).is_true()
	assert_bool(amiga.is_item_separator(17)).is_true()
	assert_str(str(amiga.get_item_metadata(6))).is_equal("amiga_ocs/hires/ntsc")
	assert_str(str(amiga.get_item_metadata(20))).is_equal("amiga_ecs/superhires_laced/pal")
	assert_array(Array(TargetProfiles.platforms())).contains_exactly(["ZX Spectrum", "C64", "Amiga", "PC"])
	assert_int(TargetProfiles.of_platform("Amiga").size()).is_equal(2)


# ECS (M7-16) ------------------------------------------------------------------------

func _ecs_mode(mode_id: StringName) -> TargetMode:
	return TargetProfiles.find(AmigaEcsProfile.ID).get_mode(mode_id)


func test_ecs_has_super_hires_in_4_of_64_colours() -> void:
	var ecs: TargetProfile = TargetProfiles.find(AmigaEcsProfile.ID)
	assert_str(ecs.name).is_equal("Amiga ECS")
	assert_str(ecs.platform).is_equal("Amiga")
	var ids: Array[String] = []
	for mode: TargetMode in ecs.modes:
		ids.append(String(mode.id))
	assert_array(ids).contains_exactly(["superhires", "superhires_laced"])
	for mode: TargetMode in ecs.modes:
		assert_int(mode.colors).is_equal(4)
		assert_int(mode.bit_depth).is_equal(2)
		assert_object(mode.fixed_palette).is_null()
		assert_int((mode.rules[0] as IndexLimitRule).count).is_equal(4)
	var shires: TargetMode = _ecs_mode(&"superhires")
	assert_object(shires.screens[0].size).is_equal(Vector2i(1280, 256))
	assert_float(shires.screens[0].pixel_aspect).is_equal_approx(0.27, 0.001)
	assert_object(shires.screens[1].size).is_equal(Vector2i(1280, 200))
	assert_float(shires.screens[1].pixel_aspect).is_equal_approx(0.21, 0.001)
	var laced: TargetMode = _ecs_mode(&"superhires_laced")
	assert_object(laced.screens[0].size).is_equal(Vector2i(1280, 512))
	assert_float(laced.screens[0].pixel_aspect).is_equal_approx(0.54, 0.001)
	assert_object(laced.screens[1].size).is_equal(Vector2i(1280, 400))
	assert_float(laced.screens[1].pixel_aspect).is_equal_approx(0.42, 0.001)
	assert_str(ecs.describe(laced, laced.screens[1])).is_equal("Amiga ECS, Super-HiRes Interlaced (NTSC)")


func test_an_ecs_document_starts_with_4_greys_at_2_bits() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(AmigaEcsProfile.ID, &"superhires", &"pal")).is_empty()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(1280, 256))
	var palette: Palette = document.get_palette()
	assert_int(palette.bit_depth).is_equal(2)
	assert_object(palette.get_colors()).is_equal(PackedColorArray([Color8(0, 0, 0), Color8(85, 85, 85),
		Color8(170, 170, 170), Color8(255, 255, 255)]))
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	# A colour needing more than 2 bits, or a fifth entry, does not suit.
	var mode: TargetMode = _ecs_mode(&"superhires")
	var finer: Palette = Palette.new(PackedColorArray([Color.BLACK, Color8(0x88, 0x44, 0x22)]))
	assert_str(mode.palette_problems(finer)[0]).contains("more than 2 bits")
	assert_object(mode.fitted_palette(finer).get_color(1)).is_equal(Color8(170, 85, 0))
	assert_str(mode.palette_problems(Palette.grayscale(5))[0]).is_equal("The palette has 5 entries; Super-HiRes shows 4.")


func test_a_2_bit_palette_is_saved_and_read() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(AmigaEcsProfile.ID, &"superhires_laced", &"ntsc")).is_empty()
	var path: String = ProjectSettings.globalize_path(create_temp_dir("amiga_ecs").path_join("shires.pforge"))
	assert_str(DocumentFile.write(session.document, path)).is_empty()
	var back: LoadResult = DocumentFile.read(path)
	assert_object(back.document).is_not_null()
	assert_int(back.document.get_palette().bit_depth).is_equal(2)
	assert_str(TargetCheck.target_text(back.document)).is_equal("amiga_ecs / superhires_laced / ntsc")


func test_a_picture_converts_to_super_hires() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(320, 200), BuiltinPalettes.make(&"db16")))
	var layer: Layer = session.get_active_layer()
	for y: int in 200:
		for x: int in 320:
			layer.set_pixel(x, y, (x / 20 + y / 25) % 16)
	layer.mark_changed(Rect2i(0, 0, 320, 200))
	assert_str(session.convert_to_target(AmigaEcsProfile.ID, &"superhires", &"pal", TargetConvert.Fit.STRETCH,
		true, ColorMapper.Dithering.ORDERED)).is_empty()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(1280, 256))
	assert_int(document.get_palette().size()).is_less_equal(4)
	assert_int(document.get_palette().bit_depth).is_equal(2)
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	assert_array(TargetCheck.clashes(document, _ecs_mode(&"superhires"))).is_empty()


func test_a_super_hires_canvas_shows_at_zoom_1() -> void:
	# 1280 wide with pixels about a quarter as wide as tall: at zoom 1 the canvas
	# is 1280 × 948 screen pixels, so a smaller area pans, as XGA does.
	var layout: CanvasLayout = CanvasLayout.new()
	layout.document_size = Vector2i(1280, 256)
	layout.pixel_aspect = 0.27
	assert_int(layout.fit_zoom(Vector2(1000, 700))).is_equal(1)
	assert_float(layout.pixel_size().y).is_equal_approx(1.0 / 0.27, 0.001)
	layout.aspect_correction = false
	assert_int(layout.fit_zoom(Vector2(2600, 600))).is_equal(2)
