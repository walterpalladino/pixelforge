extends GdUnitTestSuite
## Undo/redo keys and the canvas area's tool strokes. The action registry and the
## shortcut editor: test_actions.gd.


func _key(keycode: Key, command: bool = false, shift: bool = false) -> InputEventKey:
	return KeyPresses.key(keycode, command, shift)


func test_undo_and_redo_keys() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	assert_str(KeyPresses.action_of(screen, _key(KEY_Z, true))).is_equal("undo")
	assert_str(KeyPresses.action_of(screen, _key(KEY_Z, true, true))).is_equal("redo")
	assert_str(KeyPresses.action_of(screen, _key(KEY_Y, true))).is_equal("redo")
	assert_str(KeyPresses.action_of(screen, _key(KEY_Z))).is_empty()
	assert_str(KeyPresses.action_of(screen, _key(KEY_ESCAPE))).is_equal("cancel")
	# Held down, undo repeats; other keys do not.
	var held: InputEventKey = _key(KEY_Z, true)
	held.echo = true
	assert_str(KeyPresses.action_of(screen, held)).is_equal("undo")
	var held_save: InputEventKey = _key(KEY_S, true)
	held_save.echo = true
	assert_str(KeyPresses.action_of(screen, held_save)).is_empty()


func test_tool_keys_need_no_modifier() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	assert_str(KeyPresses.action_of(screen, _key(KEY_B))).is_equal("tool_pencil")
	assert_str(KeyPresses.action_of(screen, _key(KEY_B, true))).is_equal("make_brush")
	assert_str(KeyPresses.action_of(screen, _key(KEY_B, false, true))).is_empty()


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
