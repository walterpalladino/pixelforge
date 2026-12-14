extends GdUnitTestSuite
## Undo/redo shortcuts and the canvas area's tool strokes.


func _key(keycode: Key, command: bool = false, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.command_or_control_autoremap = command
	event.shift_pressed = shift
	return event


func test_undo_and_redo_keys() -> void:
	assert_str(Shortcuts.action_for(_key(KEY_Z, true))).is_equal(Shortcuts.UNDO)
	assert_str(Shortcuts.action_for(_key(KEY_Z, true, true))).is_equal(Shortcuts.REDO)
	assert_str(Shortcuts.action_for(_key(KEY_Y, true))).is_equal(Shortcuts.REDO)
	assert_str(Shortcuts.action_for(_key(KEY_Z))).is_equal(Shortcuts.NONE)
	assert_str(Shortcuts.action_for(_key(KEY_ESCAPE))).is_equal(Shortcuts.CANCEL)


func test_tool_keys_need_no_modifier() -> void:
	assert_bool(Shortcuts.is_plain(_key(KEY_B))).is_true()
	assert_bool(Shortcuts.is_plain(_key(KEY_B, true))).is_false()
	assert_bool(Shortcuts.is_plain(_key(KEY_B, false, true))).is_false()


func test_canvas_area_sends_strokes_in_document_pixels() -> void:
	var area: CanvasArea = auto_free(CanvasArea.new())
	add_child(area)
	area.size = Vector2(800, 600)
	area.set_document(Document.create(Vector2i(100, 50)))
	var seen: Array[String] = []
	area.pointer_pressed.connect(func(pixel: Vector2i, button: MouseButton) -> void:
		seen.append("press %s %d" % [pixel, button]))
	area.pointer_dragged.connect(func(pixel: Vector2i) -> void: seen.append("drag %s" % pixel))
	area.pointer_released.connect(func(pixel: Vector2i, button: MouseButton) -> void:
		seen.append("release %s %d" % [pixel, button]))
	# Zoom 8, canvas at (0, 100).
	area._gui_input(_button(MOUSE_BUTTON_RIGHT, true, Vector2(8, 100)))
	area._gui_input(_button(MOUSE_BUTTON_LEFT, true, Vector2(8, 100)))
	area._gui_input(_motion(Vector2(24, 116)))
	area._gui_input(_button(MOUSE_BUTTON_LEFT, false, Vector2(24, 116)))
	area._gui_input(_button(MOUSE_BUTTON_RIGHT, false, Vector2(24, 116)))
	area._gui_input(_motion(Vector2(40, 116)))
	assert_array(seen).is_equal(["press (1, 0) 2", "drag (3, 2)", "release (3, 2) 2"])


func test_left_and_right_map_to_primary_and_secondary() -> void:
	assert_int(MainScreen.ink_for(MOUSE_BUTTON_LEFT)).is_equal(Tool.Ink.PRIMARY)
	assert_int(MainScreen.ink_for(MOUSE_BUTTON_RIGHT)).is_equal(Tool.Ink.SECONDARY)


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
