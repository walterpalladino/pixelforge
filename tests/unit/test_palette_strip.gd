extends GdUnitTestSuite
## The palette strip in the bottom dock: picking primary and secondary, the
## colour pair, wrapping, and the swap key.


func _session(palette: Palette = Palette.grayscale(16)) -> EditorSession:
	return EditorSession.new(Document.create(Vector2i(8, 8), palette))


func _strip(session: EditorSession, width: float = 160.0) -> PaletteStrip:
	var strip: PaletteStrip = auto_free(PaletteStrip.new())
	strip.set_session(session)
	# Out of the tree a resize sends no signal, so fit by hand.
	strip.swatches.size = Vector2(width, 16.0)
	strip.swatches.fit()
	return strip


func _click(swatches: PaletteStrip.Swatches, index: int, button: MouseButton) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = swatches.cell_rect(index).get_center()
	swatches._gui_input(event)


func _key(keycode: Key, command: bool = false, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.command_or_control_autoremap = command
	event.shift_pressed = shift
	return event


func test_left_click_sets_primary_and_right_click_secondary() -> void:
	var session: EditorSession = _session()
	var strip: PaletteStrip = _strip(session)
	_click(strip.swatches, 12, MOUSE_BUTTON_LEFT)
	_click(strip.swatches, 3, MOUSE_BUTTON_RIGHT)
	_click(strip.swatches, 5, MOUSE_BUTTON_MIDDLE)
	assert_int(session.document.primary_index).is_equal(12)
	assert_int(session.document.secondary_index).is_equal(3)
	assert_that(strip.pair.primary_color).is_equal(session.document.get_palette().get_color(12))
	assert_that(strip.pair.secondary_color).is_equal(session.document.get_palette().get_color(3))
	# Picking colours is a setting: no undo step, the document stays clean.
	assert_int(session.undo_stack.undo_count()).is_equal(0)
	assert_bool(session.document.dirty).is_false()


func test_swatches_wrap_to_the_width() -> void:
	var strip: PaletteStrip = _strip(_session(), 160.0)
	# 16 entries fit one row of 10 full-size swatches and one of 6.
	assert_int(strip.swatches.columns()).is_equal(10)
	assert_float(strip.swatches.custom_minimum_size.y).is_equal(2 * 16.0)
	assert_int(strip.swatches.index_at(Vector2(8.0, 24.0))).is_equal(10)
	assert_int(strip.swatches.index_at(Vector2(120.0, 24.0))).is_equal(-1)
	assert_int(strip.swatches.index_at(Vector2(-1.0, 4.0))).is_equal(-1)


func test_large_palettes_shrink_to_four_rows() -> void:
	var strip: PaletteStrip = _strip(_session(BuiltinPalettes.make(&"vga_mode13h")), 640.0)
	var swatches: PaletteStrip.Swatches = strip.swatches
	# 256 entries at 16 px would need 7 rows; 64 per row at 10 px need 4.
	assert_float(swatches.cell).is_equal(10.0)
	assert_int(swatches.columns()).is_equal(64)
	assert_float(swatches.custom_minimum_size.y).is_equal(40.0)
	assert_int(swatches.index_at(Vector2(5.0, 25.0))).is_equal(128)
	assert_int(swatches.index_at(Vector2(639.0, 5.0))).is_equal(63)
	swatches.size = Vector2(1280.0, 16.0)
	swatches.fit()
	assert_float(swatches.cell).is_equal(16.0)
	assert_float(swatches.custom_minimum_size.y).is_equal(4 * 16.0)
	assert_str(swatches._get_tooltip(swatches.cell_rect(32).get_center())).is_equal("32  #0000ff")
	# Never below 8 px: a narrow strip takes more rows instead.
	swatches.size = Vector2(320.0, 16.0)
	swatches.fit()
	assert_float(swatches.cell).is_equal(8.0)
	assert_float(swatches.custom_minimum_size.y).is_equal(7 * 8.0)


func test_no_width_yet_asks_for_one_row() -> void:
	var swatches: PaletteStrip.Swatches = auto_free(PaletteStrip.Swatches.new())
	swatches.palette = BuiltinPalettes.make(&"vga_mode13h")
	assert_float(swatches.custom_minimum_size.y).is_equal(16.0)


func test_strip_follows_the_document() -> void:
	var session: EditorSession = _session()
	var strip: PaletteStrip = _strip(session)
	# The eyedropper and other tools set indices on the document directly.
	session.document.primary_index = 7
	assert_int(strip.swatches.primary).is_equal(7)
	assert_str(session.use_builtin_palette(&"game_boy")).is_empty()
	assert_object(strip.swatches.palette).is_same(session.document.get_palette())
	assert_that(strip.pair.primary_color).is_equal(session.document.get_palette().get_color(session.document.primary_index))
	session.new_document(Vector2i(8, 8), null, BuiltinPalettes.make(&"pico8"))
	assert_str(strip.swatches.palette.name).is_equal("PICO-8")
	_click(strip.swatches, 9, MOUSE_BUTTON_LEFT)
	assert_int(session.document.primary_index).is_equal(9)


func test_swap_key_and_button() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	assert_str(KeyPresses.action_of(screen, _key(KEY_X))).is_equal("swap_colors")
	assert_str(KeyPresses.action_of(screen, _key(KEY_X, true))).is_equal("cut")
	assert_str(KeyPresses.action_of(screen, _key(KEY_X, false, true))).is_empty()
	var session: EditorSession = _session()
	session.document.primary_index = 4
	session.document.secondary_index = 9
	session.swap_colors()
	assert_that(Vector2i(session.document.primary_index, session.document.secondary_index)).is_equal(Vector2i(9, 4))
	var strip: PaletteStrip = _strip(session)
	(strip.find_child("Swap", true, false) as Button).pressed.emit()
	assert_that(Vector2i(session.document.primary_index, session.document.secondary_index)).is_equal(Vector2i(4, 9))
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_main_screen_swaps_on_x() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var document: Document = screen.session.document
	var before: Vector2i = Vector2i(document.primary_index, document.secondary_index)
	assert_bool(screen.handle_key(_key(KEY_X))).is_true()
	assert_that(Vector2i(document.primary_index, document.secondary_index)).is_equal(Vector2i(before.y, before.x))
	assert_object(screen.palette_strip).is_not_null()
