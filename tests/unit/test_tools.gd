extends GdUnitTestSuite
## EditorSession, ToolManager and the Pencil.


func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(16, 16), Palette.grayscale(16))
	document.primary_index = 5
	document.secondary_index = 9
	return EditorSession.new(document)


func _opaque(layer: Layer) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y: int in layer.get_size().y:
		for x: int in layer.get_size().x:
			if layer.is_opaque(x, y):
				found.append(Vector2i(x, y))
	return found


func test_pencil_is_active_and_selected_by_b() -> void:
	var session: EditorSession = _session()
	assert_str(session.tools.active_tool.id).is_equal("pencil")
	assert_bool(session.tools.select_by_key(KEY_B)).is_true()
	assert_bool(session.tools.select_by_key(KEY_Q)).is_false()


func test_click_paints_one_pixel_with_the_primary_index() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(3, 4), Tool.Ink.PRIMARY)
	session.release(Vector2i(3, 4), Tool.Ink.PRIMARY)
	var layer: Layer = session.get_active_layer()
	assert_array(_opaque(layer)).is_equal([Vector2i(3, 4)])
	assert_int(layer.get_index(3, 4)).is_equal(5)


func test_secondary_paints_with_the_secondary_index() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(1, 1), Tool.Ink.SECONDARY)
	session.release(Vector2i(1, 1), Tool.Ink.SECONDARY)
	assert_int(session.get_active_layer().get_index(1, 1)).is_equal(9)


func test_fast_drags_leave_no_gaps() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.drag(Vector2i(15, 5))
	session.release(Vector2i(15, 15), Tool.Ink.PRIMARY)
	var expected: Array[Vector2i] = Bresenham.line(Vector2i(0, 0), Vector2i(15, 5))
	expected.append_array(Bresenham.line(Vector2i(15, 5), Vector2i(15, 15)).slice(1))
	expected.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	assert_array(_opaque(session.get_active_layer())).is_equal(expected)


func test_strokes_entering_from_outside_still_draw() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(-10, 2), Tool.Ink.PRIMARY)
	session.release(Vector2i(2, 2), Tool.Ink.PRIMARY)
	assert_array(_opaque(session.get_active_layer())).is_equal([Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)])


func test_one_stroke_is_one_undo_step() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	for x: int in 10:
		session.drag(Vector2i(x, x))
	session.release(Vector2i(10, 10), Tool.Ink.PRIMARY)
	assert_int(session.undo_stack.undo_count()).is_equal(1)
	assert_bool(session.undo()).is_true()
	assert_array(_opaque(session.get_active_layer())).is_empty()
	assert_bool(session.redo()).is_true()
	assert_int(_opaque(session.get_active_layer()).size()).is_equal(11)


func test_locked_layers_get_no_stroke_and_no_undo_step() -> void:
	var session: EditorSession = _session()
	session.get_active_layer().locked = true
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.release(Vector2i(5, 5), Tool.Ink.PRIMARY)
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_the_other_button_is_ignored_during_a_stroke() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.press(Vector2i(5, 5), Tool.Ink.SECONDARY)
	session.release(Vector2i(1, 0), Tool.Ink.SECONDARY)
	assert_bool(session.tools.is_busy()).is_true()
	session.release(Vector2i(2, 0), Tool.Ink.PRIMARY)
	assert_bool(session.tools.is_busy()).is_false()
	assert_array(_opaque(session.get_active_layer())).is_equal([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)])


func test_undo_waits_until_the_stroke_ends() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.release(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.press(Vector2i(3, 3), Tool.Ink.PRIMARY)
	assert_bool(session.undo()).is_false()
	assert_bool(session.tools.select(&"pencil")).is_false()
	session.release(Vector2i(3, 3), Tool.Ink.PRIMARY)
	assert_bool(session.undo()).is_true()


func test_cancel_takes_the_stroke_back() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.drag(Vector2i(8, 8))
	session.tools.cancel()
	assert_array(_opaque(session.get_active_layer())).is_empty()
	assert_int(session.undo_stack.undo_count()).is_equal(0)
	assert_bool(session.tools.is_busy()).is_false()


func test_active_layer_falls_back_to_the_top_layer() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	var bottom: Layer = document.get_layer(0)
	assert_bool(session.set_active_layer(bottom)).is_true()
	document.remove_layer(0)
	assert_object(session.get_active_layer()).is_same(top)
	assert_bool(session.set_active_layer(bottom)).is_false()
