extends GdUnitTestSuite
## M7-17: Amiga Extra Half-Brite. LowRes (and LowRes Interlaced) with 6 planes:
## 64 entries, 32-63 being 0-31 at half brightness (each 4-bit channel shifted
## right one bit). The made entries cannot be edited, follow their sources, and
## EHB ILBM files open as the mode.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("amiga_ehb")


func after_test() -> void:
	AppSettings.folder = "user://"


func _mode(mode_id: StringName = AmigaProfile.EHB) -> TargetMode:
	return TargetProfiles.find(AmigaProfile.ID).get_mode(mode_id)


func _session(screen_id: StringName = &"pal") -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(AmigaProfile.ID, AmigaProfile.EHB, screen_id)).is_empty()
	return session


## Whether every entry 32-63 is its source at half brightness.
func _halves_match(palette: Palette) -> bool:
	for at: int in 32:
		if palette.get_color(at + 32) != ExtraHalfBriteMode.half(palette.get_color(at)):
			return false
	return true


# The modes ------------------------------------------------------------------------------

func test_ehb_modes_are_lowres_with_64_colours() -> void:
	for mode_id: StringName in [AmigaProfile.EHB, AmigaProfile.EHB_LACED]:
		var mode: TargetMode = _mode(mode_id)
		assert_bool(mode is ExtraHalfBriteMode).is_true()
		assert_int(mode.colors).is_equal(64)
		assert_int(mode.free_colors()).is_equal(32)
		assert_int(mode.bit_depth).is_equal(4)
		assert_int((mode.rules[0] as IndexLimitRule).count).is_equal(64)
	var ehb: TargetMode = _mode()
	assert_str(ehb.name).is_equal("Extra Half-Brite")
	assert_object(ehb.screens[0].size).is_equal(Vector2i(320, 256))
	assert_object(ehb.screens[1].size).is_equal(Vector2i(320, 200))
	assert_object(_mode(AmigaProfile.EHB_LACED).screens[0].size).is_equal(Vector2i(320, 512))
	assert_float(_mode(AmigaProfile.EHB_LACED).screens[1].pixel_aspect).is_equal_approx(1.66, 0.001)
	assert_int(ehb.derived_from(31)).is_equal(-1)
	assert_int(ehb.derived_from(32)).is_equal(0)
	assert_int(ehb.derived_from(63)).is_equal(31)
	assert_int(ehb.derived_from(64)).is_equal(-1)


func test_half_brightness_halves_the_4_bit_value() -> void:
	assert_object(ExtraHalfBriteMode.half(Color8(0xFF, 0x88, 0x11))).is_equal(Color8(0x77, 0x44, 0x00))
	assert_object(ExtraHalfBriteMode.half(Color8(0xEE, 0x22, 0x33))).is_equal(Color8(0x77, 0x11, 0x11))


func test_a_new_document_has_32_colours_and_their_halves() -> void:
	var session: EditorSession = _session()
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_equal(64)
	assert_int(palette.bit_depth).is_equal(4)
	var db32: Palette = BuiltinPalettes.make(&"db32")
	for at: int in 32:
		assert_object(palette.get_color(at)).is_equal(Palette.snap(db32.get_color(at), 4))
	assert_bool(_halves_match(palette)).is_true()
	assert_array(Array(TargetCheck.problems(session.document))).is_empty()


func test_palettes_need_the_halves() -> void:
	var mode: TargetMode = _mode()
	var wrong: Palette = Palette.grayscale(64)
	wrong.bit_depth = 4
	wrong.set_colors(mode.fitted_palette(Palette.grayscale(32)).get_colors())
	wrong.set_color(40, Color.RED)
	assert_array(Array(mode.palette_problems(wrong))) \
		.contains(["Entries the machine makes from others do not match them."])
	assert_bool(_halves_match(mode.fitted_palette(wrong))).is_true()
	# 32 colours grow to 64.
	var fitted: Palette = mode.fitted_palette(Palette.grayscale(32))
	assert_int(fitted.size()).is_equal(64)
	assert_bool(_halves_match(fitted)).is_true()


# Editing --------------------------------------------------------------------------------

func test_halves_follow_their_colour_and_cannot_be_edited() -> void:
	var session: EditorSession = _session()
	var palette: Palette = session.document.get_palette()
	assert_str(session.set_palette_color(3, Color8(0xEE, 0x66, 0x22))).is_empty()
	assert_object(palette.get_color(3)).is_equal(Color8(0xEE, 0x66, 0x22))
	assert_object(palette.get_color(35)).is_equal(Color8(0x77, 0x33, 0x11))
	var before: Color = palette.get_color(40)
	assert_str(session.set_palette_color(40, Color.RED)) \
		.is_equal("Entry 40 is made from entry 8 by the machine: change entry 8 instead.")
	assert_object(palette.get_color(40)).is_equal(before)
	assert_int(session.derived_source(40)).is_equal(8)
	assert_int(session.derived_source(8)).is_equal(-1)
	# One undo step puts both back.
	session.undo_stack.undo()
	assert_bool(_halves_match(palette)).is_true()
	assert_object(palette.get_color(3)).is_not_equal(Color8(0xEE, 0x66, 0x22))


func test_live_edits_update_the_half_at_once() -> void:
	var session: EditorSession = _session()
	assert_str(session.preview_palette_color(0, Color.WHITE)).is_empty()
	assert_object(session.document.get_palette().get_color(32)).is_equal(Color8(0x77, 0x77, 0x77))
	session.commit_palette_edit()
	assert_bool(_halves_match(session.document.get_palette())).is_true()


func test_ramps_and_gradients_stay_out_of_the_halves() -> void:
	var session: EditorSession = _session()
	assert_str(session.spread_palette_gradient(28, 36, false)).contains("Entry 32 is made from entry 0")
	assert_str(session.write_ramp(30, PackedColorArray([Color.RED, Color.GREEN, Color.BLUE]))) \
		.contains("Entry 32 is made from entry 0")
	assert_str(session.spread_palette_gradient(0, 10, false)).is_empty()
	assert_bool(_halves_match(session.document.get_palette())).is_true()


func test_moving_a_colour_takes_its_half_along() -> void:
	var session: EditorSession = _session()
	var palette: Palette = session.document.get_palette()
	var layer: Layer = session.get_active_layer()
	layer.set_pixel(0, 0, 3)
	layer.set_pixel(1, 0, 35)
	layer.mark_changed(Rect2i(0, 0, 2, 1))
	var three: Color = palette.get_color(3)
	assert_str(session.move_palette_entry(3, 7, true)).is_empty()
	assert_object(palette.get_color(7)).is_equal(three)
	assert_int(layer.get_index(0, 0)).is_equal(7)
	assert_int(layer.get_index(1, 0)).is_equal(39)
	assert_bool(_halves_match(palette)).is_true()
	# Swapping without the pixels: the halves still go with their colours.
	assert_str(session.swap_palette_entries(1, 2, false)).is_empty()
	assert_bool(_halves_match(palette)).is_true()
	# A half itself does not move.
	assert_str(session.move_palette_entry(40, 41, true)).contains("follow their sources")
	assert_str(session.move_palette_entry(5, 50, true)).contains("follow their sources")


func test_sorting_the_whole_palette_sorts_the_32_colours() -> void:
	var session: EditorSession = _session()
	var palette: Palette = session.document.get_palette()
	assert_str(session.sort_palette(0, 63, PaletteOps.SortKey.LUMINANCE)).is_empty()
	assert_bool(_halves_match(palette)).is_true()
	assert_array(Array(TargetCheck.problems(session.document))).is_empty()


func test_a_new_palette_gets_its_halves() -> void:
	var session: EditorSession = _session()
	var colors: PackedColorArray = Palette.grayscale(64).get_colors()
	assert_str(session.replace_palette(Palette.new(colors, "Greys"), "Use Greys")).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_bool(_halves_match(palette)).is_true()
	assert_str(session.resize_palette(40)).is_empty()
	assert_str(session.resize_palette(64)).is_empty()
	assert_bool(_halves_match(session.document.get_palette())).is_true()


# Conversion and import ----------------------------------------------------------------

func test_a_picture_converts_to_ehb() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(320, 200), Palette.grayscale(256)))
	var layer: Layer = session.get_active_layer()
	for y: int in 200:
		for x: int in 320:
			layer.set_pixel(x, y, (x + y) % 256)
	layer.mark_changed(Rect2i(0, 0, 320, 200))
	assert_str(session.convert_to_target(AmigaProfile.ID, AmigaProfile.EHB, &"ntsc", TargetConvert.Fit.STRETCH,
		true)).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_equal(64)
	assert_bool(_halves_match(palette)).is_true()
	assert_array(Array(TargetCheck.problems(session.document))).is_empty()


func test_an_ehb_ilbm_opens_as_the_mode() -> void:
	var colors: PackedColorArray = PackedColorArray()
	for at: int in 32:
		colors.append(Color8(at * 8, 255 - at * 8, 0xF0))
	for at: int in 32:
		# As the ILBM reader halves: 8-bit values shifted.
		colors.append(Color8(colors[at].r8 >> 1, colors[at].g8 >> 1, colors[at].b8 >> 1))
	var picture: IndexedPicture = IndexedPicture.create(Vector2i(320, 200), colors)
	IndexImage.put(picture.pixels, 5, 5, 40, IndexImage.OPAQUE)
	picture.display_mode = AmigaProfile.CAMG_EHB
	var outcome: PictureImport.Outcome = PictureImport.from_contents(PictureContents.of_picture(picture), "ehb")
	var document: Document = outcome.document
	assert_str(TargetCheck.target_text(document)).is_equal("amiga_ocs / ehb / ntsc")
	assert_float(document.pixel_aspect).is_equal_approx(0.83, 0.001)
	assert_int(document.get_palette().bit_depth).is_equal(4)
	assert_bool(_halves_match(document.get_palette())).is_true()
	assert_int(document.get_layer(0).get_index(5, 5)).is_equal(40)
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	# Another size, or no EHB bit: no target.
	picture.display_mode = 0
	assert_bool(PictureImport.from_contents(PictureContents.of_picture(picture), "plain").document.has_target()).is_false()
	var small: IndexedPicture = IndexedPicture.create(Vector2i(32, 32), colors)
	small.display_mode = AmigaProfile.CAMG_EHB
	assert_bool(PictureImport.from_contents(PictureContents.of_picture(small), "small").document.has_target()).is_false()


func test_the_ilbm_reader_keeps_the_display_mode() -> void:
	var file: ByteWriter = ByteWriter.new(true)
	var header: ByteWriter = ByteWriter.new(true)
	header.u16(1).u16(1).u16(0).u16(0).u8(6).u8(0).u8(0).u8(0).u16(0).u8(1).u8(1).u16(1).u16(1)
	IffForm.add_chunk(file, "BMHD", header.bytes)
	IffForm.add_chunk(file, "CMAP", PackedByteArray([0, 0, 0, 255, 255, 255]))
	IffForm.add_chunk(file, "CAMG", PackedByteArray([0, 0, 0, 0x80]))
	var body: PackedByteArray = PackedByteArray()
	for plane: int in 6:
		body.append_array([0, 0])
	IffForm.add_chunk(file, "BODY", body)
	var picture: IndexedPicture = IlbmCodec.read(IffForm.form("ILBM", file.bytes)).frames[0]
	assert_int(picture.display_mode).is_equal(0x80)
	assert_int(picture.clone().display_mode).is_equal(0x80)


func test_the_new_dialog_offers_ehb() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	var target: OptionButton = dialog.find_child("Target", true, false) as OptionButton
	var texts: Array[String] = []
	for at: int in target.item_count:
		texts.append(target.get_item_text(at))
	assert_array(texts).contains(["Amiga OCS, Extra Half-Brite (PAL) — 320×256",
		"Amiga OCS, Extra Half-Brite Interlaced (NTSC) — 320×400"])
