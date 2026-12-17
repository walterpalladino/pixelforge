extends GdUnitTestSuite
## M7-01: the retro target framework. Profiles, modes and screens; palettes fitted
## to a mode; rules that find the places breaking them; native exporters; the
## target kept in documents and files; the session and the New dialog.
## Uses TestTarget (tests/support/test_target.gd), a made-up machine.

const V3_FILE: String = "res://tests/data/v3_one_layer.pforge"
const TEMP: String = "user://test_targets"


func before_test() -> void:
	TargetProfiles.register(TestTarget.new())
	DirAccess.make_dir_recursive_absolute(TEMP)
	AppSettings.folder = create_temp_dir("targets")


func after_test() -> void:
	TargetProfiles.unregister(TestTarget.ID)
	AppSettings.folder = "user://"


func _profile() -> TargetProfile:
	return TargetProfiles.find(TestTarget.ID)


func _document(mode: StringName, screen: StringName) -> Document:
	return _profile().make_document(mode, screen)


## Paints `pixels` (x, y → index) on a layer.
func _paint(layer: Layer, pixels: Dictionary[Vector2i, int]) -> void:
	for pixel: Vector2i in pixels:
		layer.set_pixel(pixel.x, pixel.y, pixels[pixel])


func _rects(clashes: Array[TargetClash]) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	for clash: TargetClash in clashes:
		rects.append(clash.rect)
	return rects


# Profiles --------------------------------------------------------------------------

func test_profiles_are_registered_and_found() -> void:
	assert_object(_profile()).is_not_null()
	assert_bool(TargetProfiles.all().has(_profile())).is_true()
	TargetProfiles.register(TestTarget.new())
	var same: int = 0
	for profile: TargetProfile in TargetProfiles.all():
		if profile.id == TestTarget.ID:
			same += 1
	assert_int(same).is_equal(1)
	TargetProfiles.unregister(TestTarget.ID)
	assert_object(TargetProfiles.find(TestTarget.ID)).is_null()


func test_modes_screens_and_exporters_are_looked_up() -> void:
	var profile: TargetProfile = _profile()
	assert_str(profile.get_mode(&"planes").get_screen(&"ntsc").name).is_equal("NTSC")
	assert_object(profile.get_mode(&"nope")).is_null()
	assert_object(profile.get_mode(&"planes").get_screen(&"nope")).is_null()
	assert_int(profile.exporters_for(&"cells").size()).is_equal(1)
	assert_int(profile.exporters_for(&"planes").size()).is_equal(0)
	assert_str(profile.describe(profile.get_mode(&"planes"), profile.get_mode(&"planes").screens[1])) \
		.is_equal("Test Machine, Planes (NTSC)")
	assert_str(profile.describe(profile.get_mode(&"cells"), profile.get_mode(&"cells").screens[0])) \
		.is_equal("Test Machine, Cells")


func test_a_document_for_a_target_takes_its_screen_and_palette() -> void:
	var cells: Document = _document(&"cells", &"screen")
	assert_that(cells.size).is_equal(Vector2i(32, 16))
	assert_int(cells.layer_count()).is_equal(1)
	assert_str(String(cells.target_profile)).is_equal(String(TestTarget.ID))
	assert_str(String(cells.target_mode)).is_equal("cells")
	assert_str(String(cells.target_screen)).is_equal("screen")
	assert_bool(cells.get_palette().locked).is_true()
	assert_that(cells.get_palette().get_colors()).is_equal(PackedColorArray(TestTarget.FIXED))
	var ntsc: Document = _document(&"planes", &"ntsc")
	assert_that(ntsc.size).is_equal(Vector2i(32, 20))
	assert_float(ntsc.pixel_aspect).is_equal_approx(0.83, 0.001)
	var palette: Palette = ntsc.get_palette()
	assert_int(palette.size()).is_equal(8)
	assert_int(palette.bit_depth).is_equal(4)
	assert_bool(palette.locked).is_false()
	assert_array(Array(TargetCheck.problems(ntsc))).is_empty()
	assert_object(_profile().make_document(&"planes", &"nope")).is_null()


func test_palettes_are_fitted_to_a_free_mode() -> void:
	var mode: TargetMode = _profile().get_mode(&"planes")
	var wide: Palette = Palette.grayscale(16)
	wide.set_color(1, Color8(0x13, 0x57, 0x9B))
	var problems: PackedStringArray = mode.palette_problems(wide)
	assert_int(problems.size()).is_equal(3)
	assert_str(problems[0]).contains("16 entries").contains("8")
	assert_str(problems[1]).contains("4 bits")
	assert_str(problems[2]).contains("makes from others")
	var fitted: Palette = mode.fitted_palette(wide)
	assert_int(fitted.size()).is_equal(8)
	assert_that(fitted.get_color(1)).is_equal(Palette.snap(Color8(0x13, 0x57, 0x9B), 4))
	# Entry 5 is entry 1 at half brightness.
	assert_that(fitted.get_color(5)).is_equal(TestTarget.HalfBriteMode.half(fitted.get_color(1)))
	assert_that(TestTarget.HalfBriteMode.half(Color8(0xFF, 0x77, 0x11))).is_equal(Color8(0x77, 0x33, 0x00))
	assert_array(Array(mode.palette_problems(fitted))).is_empty()
	# The palette given is not changed.
	assert_int(wide.size()).is_equal(16)


func test_a_fixed_palette_must_be_the_machines_own() -> void:
	var mode: TargetMode = _profile().get_mode(&"cells")
	var other: Palette = Palette.grayscale(4)
	assert_str(mode.palette_problems(other)[0]).contains("machine's own 4 colours")
	var fitted: Palette = mode.fitted_palette(other)
	assert_bool(fitted.locked).is_true()
	assert_array(Array(mode.palette_problems(fitted))).is_empty()


# Rules -----------------------------------------------------------------------------

func test_a_cell_with_too_many_colours_clashes() -> void:
	var document: Document = _document(&"cells", &"screen")
	var mode: TargetMode = _profile().get_mode(&"cells")
	# Clear pixels show the background (0): with 1 and 2 that is 3 colours in cell (1, 0).
	_paint(document.get_layer(0), {Vector2i(9, 1): 1, Vector2i(10, 2): 2, Vector2i(3, 3): 1})
	var clashes: Array[TargetClash] = TargetCheck.clashes(document, mode)
	assert_array(_rects(clashes)).contains_exactly([Rect2i(8, 0, 8, 8)])
	assert_str(clashes[0].message).is_equal("Cell: 3 colours, 2 allowed.")
	# Filling the rest of the cell leaves 2 colours: no clash.
	for y: int in 8:
		for x: int in range(8, 16):
			if document.get_layer(0).get_index(x, y) == 0 or not document.get_layer(0).is_opaque(x, y):
				document.get_layer(0).set_pixel(x, y, 1)
	assert_array(TargetCheck.clashes(document, mode)).is_empty()


func test_only_the_cells_touching_an_area_are_checked() -> void:
	var document: Document = _document(&"cells", &"screen")
	var mode: TargetMode = _profile().get_mode(&"cells")
	_paint(document.get_layer(0), {Vector2i(1, 1): 1, Vector2i(2, 2): 2, Vector2i(25, 9): 1, Vector2i(26, 9): 2})
	assert_int(TargetCheck.clashes(document, mode).size()).is_equal(2)
	# A pixel of the first cell brings in the whole cell.
	assert_array(_rects(TargetCheck.clashes(document, mode, Rect2i(5, 6, 1, 1)))) \
		.contains_exactly([Rect2i(0, 0, 8, 8)])
	assert_that(CellColorsRule.new(Vector2i(8, 8), 2).places(Rect2i(5, 6, 4, 4), Vector2i(32, 16))) \
		.is_equal(Rect2i(0, 0, 16, 16))
	assert_that(CellColorsRule.new(Vector2i(8, 8), 2).places(Rect2i(30, 14, 9, 9), Vector2i(36, 16))) \
		.is_equal(Rect2i(24, 8, 12, 8))


func test_a_free_background_does_not_count() -> void:
	var document: Document = _document(&"multi", &"screen")
	var mode: TargetMode = _profile().get_mode(&"multi")
	_paint(document.get_layer(0), {Vector2i(0, 0): 1, Vector2i(1, 0): 2, Vector2i(2, 0): 3})
	assert_array(TargetCheck.clashes(document, mode)).is_empty()
	document.get_layer(0).set_pixel(3, 0, 4)
	var clashes: Array[TargetClash] = TargetCheck.clashes(document, mode)
	assert_array(_rects(clashes)).contains_exactly([Rect2i(0, 0, 4, 8)])
	assert_str(clashes[0].message).is_equal("Cell: 4 colours besides the background, 3 allowed.")
	# With another background index, clear pixels show it and it is the free one;
	# index 0 then counts like any other colour.
	document.background_index = 9
	assert_str(TargetCheck.clashes(document, mode)[0].message).contains("4 colours")
	document.get_layer(0).set_pixel(0, 1, 0)
	assert_str(TargetCheck.clashes(document, mode)[0].message).contains("5 colours")


func test_entries_past_the_limit_clash_in_runs() -> void:
	var document: Document = _document(&"planes", &"pal")
	document.get_palette().resize(16)
	var mode: TargetMode = _profile().get_mode(&"planes")
	_paint(document.get_layer(0), {Vector2i(2, 1): 8, Vector2i(3, 1): 12, Vector2i(4, 1): 3, Vector2i(31, 5): 9})
	var clashes: Array[TargetClash] = TargetCheck.clashes(document, mode)
	assert_array(_rects(clashes)).contains_exactly([Rect2i(2, 1, 2, 1), Rect2i(31, 5, 1, 1)])
	assert_str(clashes[0].message).contains("past the first 8")
	assert_array(Array(TargetCheck.problems(document))).contains(["The palette has 16 entries; Planes shows 8."])


func test_rules_check_the_picture_as_exported() -> void:
	var document: Document = _document(&"cells", &"screen")
	var mode: TargetMode = _profile().get_mode(&"cells")
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	_paint(document.get_layer(0), {Vector2i(0, 0): 1})
	_paint(top, {Vector2i(1, 0): 2})
	assert_int(TargetCheck.clashes(document, mode).size()).is_equal(1)
	# Hidden layers are not exported, so they do not count.
	top.visible = false
	assert_array(TargetCheck.clashes(document, mode)).is_empty()
	top.visible = true
	# An opaque pixel above hides the one below.
	_paint(top, {Vector2i(0, 0): 2})
	document.get_layer(0).set_pixel(1, 0, 0, 0)
	assert_int(CellColorsRule.cell_indices(TargetCheck.picture_of(document).get_data(), 32, Rect2i(0, 0, 8, 8),
		0).size()).is_equal(2)


# Exporters -------------------------------------------------------------------------

func test_an_exporter_writes_its_mode() -> void:
	var exporter: TargetExporter = _profile().exporters_for(&"cells")[0]
	var picture: Image = IndexImage.create(Vector2i(32, 16))
	picture.set_pixel(3, 2, IndexImage.encode(2, IndexImage.OPAQUE))
	var shown: AttributePicture = AttributePicture.new(picture, 0)
	assert_array(Array(exporter.problems(shown, _profile().get_mode(&"cells")))).is_empty()
	var bytes: PackedByteArray = exporter.write(shown, _profile().get_mode(&"cells"))
	assert_int(bytes.size()).is_equal(32 * 16)
	assert_int(bytes[2 * 32 + 3]).is_equal(2)
	var wrong: AttributePicture = AttributePicture.new(IndexImage.create(Vector2i(8, 8)), 0)
	assert_str(exporter.problems(wrong, _profile().get_mode(&"cells"))[0]).contains("32×16")
	assert_bool(exporter.can_read()).is_false()
	assert_str(exporter.filter()).is_equal("*.raw ; Raw bytes")


# Documents and files ---------------------------------------------------------------

func test_the_target_is_part_of_the_document() -> void:
	var document: Document = Document.create(Vector2i(32, 16))
	document.mark_saved("")
	assert_bool(document.has_target()).is_false()
	document.set_target(TestTarget.ID, &"cells", &"screen")
	assert_bool(document.has_target()).is_true()
	assert_bool(document.dirty).is_true()
	assert_object(TargetProfiles.choice_of(document).mode).is_same(_profile().get_mode(&"cells"))
	document.set_target(&"", &"cells", &"screen")
	assert_bool(document.has_target()).is_false()
	assert_str(String(document.target_mode)).is_empty()


func test_the_target_is_saved_and_read() -> void:
	var path: String = ProjectSettings.globalize_path(TEMP.path_join("target.pforge"))
	assert_str(DocumentFile.write(_document(&"planes", &"ntsc"), path)).is_empty()
	var loaded: LoadResult = DocumentFile.read(path)
	assert_bool(loaded.is_ok()).is_true()
	assert_str(String(loaded.document.target_profile)).is_equal(String(TestTarget.ID))
	assert_str(String(loaded.document.target_mode)).is_equal("planes")
	assert_str(String(loaded.document.target_screen)).is_equal("ntsc")


func test_format_3_documents_open_without_a_target() -> void:
	var loaded: LoadResult = DocumentFile.read(ProjectSettings.globalize_path(V3_FILE))
	assert_bool(loaded.is_ok()).override_failure_message(loaded.error).is_true()
	assert_bool(loaded.document.has_target()).is_false()
	assert_int(loaded.document.get_layer(0).get_index(3, 4)).is_equal(9)
	assert_int(MigrationChain.LATEST).is_greater_equal(4)


func test_an_unknown_target_is_kept_and_reported() -> void:
	var path: String = ProjectSettings.globalize_path(TEMP.path_join("unknown.pforge"))
	var document: Document = _document(&"cells", &"screen")
	assert_str(DocumentFile.write(document, path)).is_empty()
	TargetProfiles.unregister(TestTarget.ID)
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.open(path)).is_empty()
	assert_object(session.target_choice()).is_null()
	assert_str(String(session.document.target_profile)).is_equal(String(TestTarget.ID))
	assert_str(" ".join(session.open_warnings)).contains("does not know").contains("test_machine / cells / screen")
	# Saved again, the ids are still there for a PixelForge that knows the target.
	var again: String = ProjectSettings.globalize_path(TEMP.path_join("again.pforge"))
	assert_str(DocumentFile.write(session.document, again)).is_empty()
	assert_str(String(DocumentFile.read(again).document.target_mode)).is_equal("cells")


func test_problems_with_a_known_target_are_reported_on_open() -> void:
	var path: String = ProjectSettings.globalize_path(TEMP.path_join("problems.pforge"))
	var document: Document = Document.create(Vector2i(40, 16), Palette.grayscale(4))
	document.set_target(TestTarget.ID, &"cells", &"screen")
	assert_str(DocumentFile.write(document, path)).is_empty()
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.open(path)).is_empty()
	var warnings: String = " ".join(session.open_warnings)
	assert_str(warnings).contains("The canvas is 40×16; Test Machine, Cells is 32×16.")
	assert_str(warnings).contains("machine's own 4 colours")


# Session ---------------------------------------------------------------------------

func test_the_session_makes_a_document_for_a_target() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(TestTarget.ID, &"planes", &"pal")).is_empty()
	assert_that(session.document.size).is_equal(Vector2i(32, 24))
	assert_bool(session.document.dirty).is_false()
	assert_str(session.target_choice().describe()).is_equal("Test Machine, Planes (PAL)")
	assert_str(session.new_target_document(&"nothing", &"planes", &"pal")).contains("does not know")
	assert_that(session.document.size).is_equal(Vector2i(32, 24))


func test_setting_a_target_needs_its_size_and_can_be_undone() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(32, 20)))
	assert_str(session.set_target(TestTarget.ID, &"cells", &"screen")).contains("resize the canvas first")
	assert_bool(session.document.has_target()).is_false()
	assert_str(session.set_target(TestTarget.ID, &"planes", &"ntsc")).is_empty()
	assert_str(String(session.document.target_screen)).is_equal("ntsc")
	assert_str(session.undo_stack.undo_label()).contains("Set Target")
	session.clear_target()
	assert_bool(session.document.has_target()).is_false()
	session.undo_stack.undo()
	assert_str(String(session.document.target_mode)).is_equal("planes")
	session.undo_stack.undo()
	assert_bool(session.document.has_target()).is_false()
	session.undo_stack.redo()
	assert_str(String(session.document.target_profile)).is_equal(String(TestTarget.ID))


# New dialog ------------------------------------------------------------------------

func test_the_new_dialog_offers_targets_only_when_there_are_some() -> void:
	TargetProfiles.unregister(TestTarget.ID)
	for profile: TargetProfile in TargetProfiles.built_in():
		TargetProfiles.unregister(profile.id)
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	var target: OptionButton = dialog.find_child("Target", true, false) as OptionButton
	assert_bool(target.visible).is_false()
	TargetProfiles.register(TestTarget.new())
	dialog.refresh_targets()
	assert_bool(target.visible).is_true()
	# None, then a heading and the four screens of the test machine.
	assert_int(target.item_count).is_equal(6)
	assert_str(target.get_item_text(5)).is_equal("Test Machine, Multi — 16×16")
	assert_str(target.get_item_text(3)).is_equal("Test Machine, Planes (PAL) — 32×24")
	for profile: TargetProfile in TargetProfiles.built_in():
		TargetProfiles.register(profile)


func test_choosing_a_target_in_the_new_dialog_makes_its_document() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	var dialog: NewDocumentDialog = screen.find_child("NewDocument", true, false) as NewDocumentDialog
	if dialog == null:
		for child: Node in screen.get_children():
			if child is NewDocumentDialog:
				dialog = child as NewDocumentDialog
	dialog.refresh_targets()
	dialog.select_target(TestTarget.ID, &"planes", &"ntsc")
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(32, 20))
	assert_bool(dialog.get_target() != null).is_true()
	dialog.confirmed.emit()
	assert_that(screen.session.document.size).is_equal(Vector2i(32, 20))
	assert_str(String(screen.session.document.target_screen)).is_equal("ntsc")
	# None goes back to sizes and palettes.
	dialog.select_target(&"", &"", &"")
	assert_object(dialog.get_target()).is_null()
	dialog.set_custom_size(Vector2i(20, 10))
	dialog.confirmed.emit()
	assert_bool(screen.session.document.has_target()).is_false()
	assert_that(screen.session.document.size).is_equal(Vector2i(20, 10))
