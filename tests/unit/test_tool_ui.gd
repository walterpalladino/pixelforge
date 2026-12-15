extends GdUnitTestSuite
## The toolbox, the tool options panel, the brush cursor and the symmetry handles.


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _button(index: MouseButton, pressed: bool, at: Vector2) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = at
	return event


func _motion(at: Vector2) -> InputEventMouseMotion:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	return event


func _modifier_key(keycode: Key, pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = pressed
	event.shift_pressed = keycode == KEY_SHIFT and not pressed
	return event


## A canvas area of 800×600 showing a 100×50 document: zoom 8, canvas at (0, 100).
func _area() -> CanvasArea:
	var area: CanvasArea = auto_free(CanvasArea.new())
	add_child(area)
	area.size = Vector2(800, 600)
	area.set_document(Document.create(Vector2i(100, 50)))
	return area


func test_toolbox_shows_and_selects_the_tools() -> void:
	var screen: MainScreen = _screen()
	var toolbox: Toolbox = screen.toolbox
	assert_int(toolbox.get_child_count()).is_equal(10)
	assert_bool(toolbox.get_button(&"pencil").button_pressed).is_true()
	assert_str(toolbox.get_button(&"line").tooltip_text).is_equal("Line (L)")
	toolbox.get_button(&"fill").pressed.emit()
	assert_str(screen.session.tools.active_tool.id).is_equal("fill")
	screen.session.tools.select_by_key(KEY_R)
	assert_bool(toolbox.get_button(&"box").button_pressed).is_true()
	assert_bool(toolbox.get_button(&"fill").button_pressed).is_false()


func test_options_follow_the_active_tool() -> void:
	var screen: MainScreen = _screen()
	var panel: ToolOptionsPanel = screen.tool_options
	assert_int(panel.get_option_controls().size()).is_equal(6)
	var size_spin: SpinBox = panel.get_option_controls()[0] as SpinBox
	assert_float(size_spin.value).is_equal(1.0)
	size_spin.value = 6.0
	assert_int(screen.session.brush.size).is_equal(6)
	var style: OptionButton = panel.get_option_controls()[2] as OptionButton
	style.item_selected.emit(Dither.Style.BAYER_4)
	assert_int(screen.session.brush.style).is_equal(Dither.Style.BAYER_4)
	var perfect: CheckBox = panel.get_option_controls()[4] as CheckBox
	perfect.button_pressed = true
	assert_bool(screen.session.brush.pixel_perfect).is_true()
	# Box shares the brush size as its line width.
	screen.session.tools.select(&"box")
	await get_tree().process_frame
	assert_int(panel.get_option_controls().size()).is_equal(2)
	assert_float((panel.get_option_controls()[1] as SpinBox).value).is_equal(6.0)


func test_symmetry_settings_show_for_tools_that_mirror() -> void:
	var screen: MainScreen = _screen()
	var symmetry: Control = screen.tool_options.get_node("Symmetry") as Control
	assert_bool(symmetry.visible).is_true()
	var mode: OptionButton = symmetry.find_children("*", "OptionButton", true, false)[0] as OptionButton
	mode.item_selected.emit(Symmetry.Mode.BOTH)
	assert_int(screen.session.symmetry.mode).is_equal(Symmetry.Mode.BOTH)
	assert_int(screen.canvas_area.symmetry_overlay.mode).is_equal(Symmetry.Mode.BOTH)
	screen.session.tools.select(&"eyedropper")
	assert_bool(symmetry.visible).is_false()


func test_brush_cursor_follows_the_tool() -> void:
	var screen: MainScreen = _screen()
	var cursor: BrushCursor = screen.canvas_area.brush_cursor
	assert_int(cursor.segments().size()).is_equal(8)
	screen.session.brush.size = 4
	assert_int(cursor.segments().size()).is_equal(32)
	# Box and Ellipse show a single pixel: their brush size is a line width.
	screen.session.tools.select(&"box")
	assert_int(cursor.segments().size()).is_equal(8)


func test_brush_cursor_sits_on_the_pixel_under_the_pointer() -> void:
	var area: CanvasArea = _area()
	area.set_brush_cursor(1, Brush.Shape.SQUARE)
	area._gui_input(_motion(Vector2(20, 110)))
	assert_bool(area.brush_cursor.shown).is_true()
	assert_that(area.brush_cursor.pixel).is_equal(Vector2i(2, 1))
	assert_bool(area.brush_cursor.segments().has(Vector2(16, 8))).is_true()
	area.notification(Control.NOTIFICATION_MOUSE_EXIT)
	assert_bool(area.brush_cursor.shown).is_false()


func test_shift_and_alt_reach_the_tools() -> void:
	var area: CanvasArea = _area()
	var seen: Array[String] = []
	area.modifiers_changed.connect(func(shift: bool, alt: bool) -> void: seen.append("%s %s" % [shift, alt]))
	area._unhandled_key_input(_modifier_key(KEY_SHIFT, true))
	area._unhandled_key_input(_modifier_key(KEY_SHIFT, false))
	var click: InputEventMouseButton = _button(MOUSE_BUTTON_LEFT, true, Vector2(8, 108))
	click.alt_pressed = true
	area._gui_input(click)
	assert_array(seen).is_equal(["true false", "false false", "false true"])


func test_symmetry_handles_move_the_axis_and_paint_nothing() -> void:
	var area: CanvasArea = _area()
	area.set_symmetry(Symmetry.Mode.HORIZONTAL, Vector2(50, 25))
	var axes: Array[Vector2] = []
	var presses: Array[Vector2i] = []
	area.symmetry_axis_dragged.connect(func(axis: Vector2) -> void: axes.append(axis))
	area.pointer_pressed.connect(func(pixel: Vector2i, _button: MouseButton) -> void: presses.append(pixel))
	# The handle sits just above the document's top edge, on the axis.
	area._gui_input(_button(MOUSE_BUTTON_LEFT, true, Vector2(400, 92)))
	area._gui_input(_motion(Vector2(480, 95)))
	area._gui_input(_button(MOUSE_BUTTON_LEFT, false, Vector2(480, 95)))
	assert_array(axes).is_equal([Vector2(60, 25)])
	assert_array(presses).is_empty()
	# Without symmetry there is no handle there.
	area.set_symmetry(Symmetry.Mode.VERTICAL, Vector2(50, 25))
	area._gui_input(_button(MOUSE_BUTTON_LEFT, true, Vector2(400, 92)))
	assert_int(presses.size()).is_equal(1)


func test_main_screen_moves_the_session_axis() -> void:
	var screen: MainScreen = _screen()
	screen.session.set_symmetry_mode(Symmetry.Mode.VERTICAL)
	screen.canvas_area.symmetry_axis_dragged.emit(Vector2(40, 12.2))
	assert_that(screen.session.symmetry.axis).is_equal(Vector2(40, 12))
	assert_that(screen.canvas_area.symmetry_overlay.axis).is_equal(Vector2(40, 12))


func test_options_show_changes_made_elsewhere() -> void:
	var screen: MainScreen = _screen()
	var controls: Array[Control] = screen.tool_options.get_option_controls()
	screen.session.brush.size = 8
	screen.session.brush.shape = Brush.Shape.DIAMOND
	screen.session.brush.pixel_perfect = true
	assert_float((controls[0] as SpinBox).value).is_equal(8.0)
	assert_int((controls[1] as OptionButton).selected).is_equal(Brush.Shape.DIAMOND)
	assert_bool((controls[4] as CheckBox).button_pressed).is_true()
	# The same controls, not new ones.
	assert_object(screen.tool_options.get_option_controls()[0]).is_same(controls[0])
