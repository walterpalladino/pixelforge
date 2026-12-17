extends GdUnitTestSuite
## M7-07: the FLASH attribute. A per-cell flag kept in the document (and in the
## .pforge file from format 5); a flashing cell shows its two colours swapped
## every other `flash_seconds` of the cycling clock (16 frames at 50 Hz on the
## ZX Spectrum). Image > Toggle Flash sets it on the cells the selection touches.

const V4_FILE: String = "res://tests/data/v4_spectrum.pforge"
const V5_FILE: String = "res://tests/data/v5_flash.pforge"
const BLACK: int = 0
const RED: int = 2
const WHITE: int = 7


func before_test() -> void:
	AppSettings.folder = create_temp_dir("flash")


func after_test() -> void:
	AppSettings.folder = "user://"


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	return session


func _select(session: EditorSession, rect: Rect2i) -> void:
	var mask: SelectionMask = SelectionMask.new(session.document.size)
	mask.select_rect(rect)
	assert_str(session.set_selection(mask, "Select")).is_empty()


func _paint(layer: Layer, rect: Rect2i, index: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			layer.set_pixel(x, y, index)
	layer.mark_changed(rect)


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _color(session: EditorSession, index: int) -> Color:
	var color: Color = session.document.get_palette().get_color(index)
	color.a = 1.0
	return color


# Flags ------------------------------------------------------------------------------

func test_the_spectrum_flashes_every_16_frames() -> void:
	var mode: TargetMode = TargetProfiles.find(ZxSpectrumProfile.ID).get_mode(&"screen")
	assert_object(mode.attribute_cell).is_equal(Vector2i(8, 8))
	assert_bool(mode.flash).is_true()
	assert_float(mode.flash_seconds).is_equal_approx(0.32, 0.0001)
	assert_object(EditorSession.new(Document.create(Vector2i(8, 8))).flash_cell()).is_equal(Vector2i.ZERO)


func test_toggle_flash_sets_the_cells_the_selection_touches() -> void:
	var session: EditorSession = _session()
	assert_str(session.toggle_flash()).is_not_empty()
	_select(session, Rect2i(6, 2, 4, 1))
	assert_str(session.toggle_flash()).is_empty()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_true()
	assert_bool(session.is_flashing(Vector2i(15, 7))).is_true()
	assert_bool(session.is_flashing(Vector2i(16, 0))).is_false()
	assert_bool(session.is_flashing(Vector2i(0, 8))).is_false()
	assert_bool(session.document.dirty).is_true()
	# Every touched cell flashes: toggled off.
	assert_str(session.toggle_flash()).is_empty()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_false()
	assert_object(session.document.target_cells).is_null()
	assert_bool(session.undo()).is_true()
	assert_bool(session.is_flashing(Vector2i(8, 0))).is_true()
	assert_bool(session.undo()).is_true()
	assert_bool(session.is_flashing(Vector2i(8, 0))).is_false()
	assert_bool(session.redo()).is_true()
	assert_bool(session.is_flashing(Vector2i(8, 0))).is_true()


func test_a_partly_flashing_selection_turns_on() -> void:
	var session: EditorSession = _session()
	_select(session, Rect2i(0, 0, 8, 8))
	assert_str(session.toggle_flash()).is_empty()
	_select(session, Rect2i(0, 0, 16, 8))
	assert_str(session.toggle_flash()).is_empty()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_true()
	assert_bool(session.is_flashing(Vector2i(8, 0))).is_true()


func test_flips_and_rotations_carry_the_flags() -> void:
	var session: EditorSession = _session()
	assert_str(session.set_flash(Rect2i(0, 0, 1, 1), true)).is_empty()
	assert_bool(session.flip_canvas(true)).is_true()
	assert_bool(session.is_flashing(Vector2i(255, 0))).is_true()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_false()
	assert_bool(session.flip_canvas(false)).is_true()
	assert_bool(session.is_flashing(Vector2i(255, 191))).is_true()
	assert_bool(session.undo()).is_true()
	assert_bool(session.undo()).is_true()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_true()
	assert_bool(session.rotate_canvas(true)).is_true()
	assert_object(session.document.size).is_equal(Vector2i(192, 256))
	# The top left corner turns to the top right.
	assert_bool(session.is_flashing(Vector2i(191, 0))).is_true()
	assert_int(session.document.target_cells.flags.count(TargetCells.FLAG_FLASH)).is_equal(1)
	assert_object(session.document.target_cells.grid).is_equal(Vector2i(24, 32))


func test_resizing_clears_the_flags_and_undo_brings_them_back() -> void:
	var session: EditorSession = _session()
	assert_str(session.set_flash(Rect2i(8, 8, 1, 1), true)).is_empty()
	assert_bool(session.resize_canvas(Vector2i(128, 96), Vector2i.ZERO)).is_true()
	assert_object(session.document.target_cells).is_null()
	assert_bool(session.undo()).is_true()
	assert_bool(session.is_flashing(Vector2i(8, 8))).is_true()


# Drawing ----------------------------------------------------------------------------

func test_the_renderer_swaps_each_flashing_cell_s_colours() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 8, 8), WHITE)
	_paint(layer, Rect2i(2, 2, 3, 3), RED)
	_paint(layer, Rect2i(8, 0, 8, 8), RED)
	assert_object(session.flash.get_image()).is_null()
	assert_bool(session.flash.is_flashing()).is_false()
	assert_str(session.set_flash(Rect2i(0, 0, 16, 1), true)).is_empty()
	var image: Image = session.flash.get_image()
	assert_object(image).is_not_null()
	assert_object(image.get_pixel(0, 0)).is_equal(_color(session, RED))
	assert_object(image.get_pixel(3, 3)).is_equal(_color(session, WHITE))
	# One colour: nothing to swap with yet.
	assert_float(image.get_pixel(9, 1).a).is_equal(0.0)
	# Cells that do not flash stay clear.
	assert_float(image.get_pixel(20, 1).a).is_equal(0.0)
	# The picture follows the pixels.
	_paint(layer, Rect2i(9, 1, 1, 1), BLACK)
	assert_object(session.flash.get_image().get_pixel(9, 1)).is_equal(_color(session, RED))
	assert_object(session.flash.get_image().get_pixel(10, 1)).is_equal(_color(session, BLACK))
	assert_str(session.set_flash(Rect2i(0, 0, 16, 1), false)).is_empty()
	assert_object(session.flash.get_image()).is_null()


func test_the_halves_follow_the_clock() -> void:
	var session: EditorSession = _session()
	assert_str(session.set_flash(Rect2i(0, 0, 1, 1), true)).is_empty()
	var flash: FlashRenderer = session.flash
	assert_bool(flash.is_swapped(0.0)).is_false()
	assert_bool(flash.is_swapped(0.31)).is_false()
	assert_bool(flash.is_swapped(0.32)).is_true()
	assert_bool(flash.is_swapped(0.63)).is_true()
	assert_bool(flash.is_swapped(0.64)).is_false()


# Interface --------------------------------------------------------------------------

func test_the_canvas_shows_the_swapped_half_with_the_clock() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 4, 8), RED)
	_paint(layer, Rect2i(4, 0, 4, 8), WHITE)
	var flash: AttributeLayer = screen.canvas_area.flash_layer
	screen.clock.time = 0.4
	assert_bool(flash.visible).is_false()
	assert_str(session.set_flash(Rect2i(0, 0, 1, 1), true)).is_empty()
	assert_bool(flash.has_picture()).is_true()
	assert_bool(flash.visible).is_true()
	screen.clock.time = 0.7
	assert_bool(flash.visible).is_false()
	screen.clock.time = 1.0
	assert_bool(flash.visible).is_true()
	# Cycling off: the cells hold still.
	screen.clock.enabled = false
	assert_bool(flash.visible).is_false()
	screen.clock.enabled = true
	assert_bool(flash.visible).is_true()


func test_the_image_menu_toggles_flash() -> void:
	var screen: MainScreen = _screen()
	var image: PopupMenu = screen.find_child("Image", true, false) as PopupMenu
	var at: int = image.get_item_index(MainScreen.ImageItem.FLASH)
	assert_str(image.get_item_text(at)).is_equal("Toggle Flash")
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_true()
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_true()
	_select(session, Rect2i(0, 0, 8, 8))
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_false()
	screen.run_image_item(MainScreen.ImageItem.FLASH)
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_true()


# File -------------------------------------------------------------------------------

func test_the_flags_are_saved_and_read() -> void:
	var session: EditorSession = _session()
	assert_str(session.set_flash(Rect2i(16, 8, 1, 1), true)).is_empty()
	var path: String = ProjectSettings.globalize_path(create_temp_dir("flash_file").path_join("flash.pforge"))
	assert_str(DocumentFile.write(session.document, path)).is_empty()
	var loaded: LoadResult = DocumentFile.read(path)
	assert_bool(loaded.is_ok()).override_failure_message(loaded.error).is_true()
	assert_array(Array(loaded.warnings)).is_empty()
	assert_object(loaded.document.target_cells.cell).is_equal(Vector2i(8, 8))
	assert_int(loaded.document.flags_at(Vector2i(16, 8))).is_equal(TargetCells.FLAG_FLASH)
	assert_int(loaded.document.flags_at(Vector2i(0, 0))).is_equal(0)
	assert_int(loaded.document.target_cells.flags.size()).is_equal(32 * 24)


func test_format_4_documents_open_without_flags() -> void:
	assert_int(MigrationChain.LATEST).is_greater_equal(5)
	var loaded: LoadResult = DocumentFile.read(ProjectSettings.globalize_path(V4_FILE))
	assert_bool(loaded.is_ok()).override_failure_message(loaded.error).is_true()
	assert_array(Array(loaded.warnings)).is_empty()
	assert_str(String(loaded.document.target_profile)).is_equal(String(ZxSpectrumProfile.ID))
	assert_object(loaded.document.target_cells).is_null()
	assert_int(loaded.document.get_layer(0).get_index(3, 4)).is_equal(RED)


func test_format_5_flags_are_read() -> void:
	var loaded: LoadResult = DocumentFile.read(ProjectSettings.globalize_path(V5_FILE))
	assert_bool(loaded.is_ok()).override_failure_message(loaded.error).is_true()
	assert_array(Array(loaded.warnings)).is_empty()
	assert_int(loaded.document.flags_at(Vector2i(8, 8))).is_equal(TargetCells.FLAG_FLASH)
	assert_int(loaded.document.flags_at(Vector2i(0, 0))).is_equal(0)
	var session: EditorSession = EditorSession.new(loaded.document)
	assert_bool(session.is_flashing(Vector2i(8, 8))).is_true()
	assert_array(Array(session.target_cells().colors_at(Vector2i(8, 8)))).contains_exactly([-1, -1])
