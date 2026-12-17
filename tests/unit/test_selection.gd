extends GdUnitTestSuite
## M4 selection: the mask, select by colour, clipping, the floating selection,
## the clipboard, selection actions, crop and the marching ants.


func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(16, 16), Palette.grayscale(16))
	document.primary_index = 5
	document.secondary_index = 9
	return EditorSession.new(document)


## Paints rows of indices on the active layer from (0, 0); "." is transparent,
## digits and letters are indices (hex).
func _paint(session: EditorSession, rows: Array[String]) -> void:
	var layer: Layer = session.get_active_layer()
	for y: int in rows.size():
		for x: int in rows[y].length():
			var mark: String = rows[y][x]
			if mark != ".":
				layer.set_pixel(x, y, mark.hex_to_int())


## The active layer's top-left `width` × `height` as rows (see _paint).
func _rows(session: EditorSession, width: int, height: int) -> Array[String]:
	var layer: Layer = session.get_active_layer()
	var rows: Array[String] = []
	for y: int in height:
		var row: String = ""
		for x: int in width:
			row += "%x" % layer.get_index(x, y) if layer.is_opaque(x, y) else "."
		rows.append(row)
	return rows


func _mask_rows(mask: SelectionMask, width: int, height: int) -> Array[String]:
	var rows: Array[String] = []
	for y: int in height:
		var row: String = ""
		for x: int in width:
			row += "#" if mask != null and mask.is_selected(x, y) else "."
		rows.append(row)
	return rows


func _click(session: EditorSession, pixel: Vector2i, button: Tool.Ink = Tool.Ink.PRIMARY) -> void:
	session.press(pixel, button)
	session.release(pixel, button)


func _drag(session: EditorSession, from: Vector2i, to: Vector2i) -> void:
	session.press(from, Tool.Ink.PRIMARY)
	session.drag(to)
	session.release(to, Tool.Ink.PRIMARY)


func _select_rect(session: EditorSession, rect: Rect2i) -> void:
	var mask: SelectionMask = SelectionMask.new(session.document.size)
	mask.select_rect(rect)
	session.set_selection(mask, "Select")


# Mask ---------------------------------------------------------------------------

func test_mask_combines_by_each_operation() -> void:
	var a: SelectionMask = SelectionMask.new(Vector2i(4, 1))
	a.select_rect(Rect2i(0, 0, 2, 1))
	var b: SelectionMask = SelectionMask.new(Vector2i(4, 1))
	b.select_rect(Rect2i(1, 0, 2, 1))
	assert_array(_mask_rows(a.combined(b, SelectionMask.Op.REPLACE), 4, 1)).is_equal([".##."])
	assert_array(_mask_rows(a.combined(b, SelectionMask.Op.ADD), 4, 1)).is_equal(["###."])
	assert_array(_mask_rows(a.combined(b, SelectionMask.Op.SUBTRACT), 4, 1)).is_equal(["#..."])
	assert_array(_mask_rows(a.combined(b, SelectionMask.Op.INTERSECT), 4, 1)).is_equal([".#.."])
	assert_array(_mask_rows(a, 4, 1)).is_equal(["##.."])
	assert_array(_mask_rows(a.inverted(), 4, 1)).is_equal(["..##"])


func test_mask_bounds_count_and_emptiness() -> void:
	var mask: SelectionMask = SelectionMask.new(Vector2i(8, 8))
	assert_bool(mask.is_empty()).is_true()
	assert_bool(mask.bounds().has_area()).is_false()
	mask.set_selected(2, 3, true)
	mask.set_selected(5, 1, true)
	assert_bool(mask.is_empty()).is_false()
	assert_int(mask.count()).is_equal(2)
	assert_that(mask.bounds()).is_equal(Rect2i(2, 1, 4, 3))
	assert_int(SelectionMask.full(Vector2i(3, 2)).count()).is_equal(6)


func test_mask_region_place_flip_and_rotate() -> void:
	var mask: SelectionMask = SelectionMask.new(Vector2i(3, 2))
	mask.set_selected(0, 0, true)
	mask.set_selected(1, 0, true)
	mask.set_selected(0, 1, true)
	assert_array(_mask_rows(mask.flipped(true), 3, 2)).is_equal([".##", "..#"])
	assert_array(_mask_rows(mask.flipped(false), 3, 2)).is_equal(["#..", "##."])
	var turned: SelectionMask = mask.rotated(true)
	assert_that(turned.size).is_equal(Vector2i(2, 3))
	assert_array(_mask_rows(turned, 2, 3)).is_equal(["##", ".#", ".."])
	assert_array(_mask_rows(mask.placed(Vector2i(4, 3), Vector2i(2, 1)), 4, 3)).is_equal(["....", "..##", "..#."])
	assert_array(_mask_rows(mask.placed(Vector2i(2, 2), Vector2i(-1, 0)), 2, 2)).is_equal(["#.", ".."])
	assert_array(_mask_rows(mask.region(Rect2i(1, 0, 3, 2)), 3, 2)).is_equal(["#..", "..."])


# Select by colour ---------------------------------------------------------------

func test_select_tool_is_w_and_replaces_with_a_contiguous_region() -> void:
	var session: EditorSession = _session()
	_paint(session, ["11.1", "1..1"])
	assert_bool(session.tools.select_by_key(KEY_W)).is_true()
	_click(session, Vector2i(0, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 2)).is_equal(["##..", "#..."])
	_click(session, Vector2i(3, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 2)).is_equal(["...#", "...#"])


func test_global_region_and_tolerance_in_index_steps() -> void:
	var session: EditorSession = _session()
	_paint(session, ["3456", "....", "5..9"])
	var tool: SelectTool = session.tools.get_tool(&"select") as SelectTool
	session.tools.select(&"select")
	tool.region = 1
	_click(session, Vector2i(2, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 3)).is_equal(["..#.", "....", "#..."])
	tool.tolerance = 1
	_click(session, Vector2i(2, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 3)).is_equal([".###", "....", "#..."])


func test_shift_adds_alt_subtracts_and_both_intersect() -> void:
	var session: EditorSession = _session()
	_paint(session, ["1122"])
	var tool: SelectTool = session.tools.get_tool(&"select") as SelectTool
	session.tools.select(&"select")
	tool.tolerance = 1
	_click(session, Vector2i(0, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 1)).is_equal(["####"])
	tool.tolerance = 0
	session.tools.set_modifiers(false, true)
	_click(session, Vector2i(3, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 1)).is_equal(["##.."])
	session.tools.set_modifiers(true, false)
	_click(session, Vector2i(2, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 1)).is_equal(["####"])
	session.tools.set_modifiers(true, true)
	_click(session, Vector2i(0, 0))
	assert_array(_mask_rows(session.selection.mask, 4, 1)).is_equal(["##.."])
	# Alt with the Select tool did not call the eyedropper.
	assert_int(session.document.primary_index).is_equal(5)


func test_each_selection_change_is_an_undo_step_and_keeps_the_document_clean() -> void:
	var session: EditorSession = _session()
	session.select_all()
	assert_int(session.selection.mask.count()).is_equal(256)
	_select_rect(session, Rect2i(1, 1, 2, 2))
	session.invert_selection()
	assert_int(session.selection.mask.count()).is_equal(252)
	assert_bool(session.document.dirty).is_false()
	session.deselect()
	assert_bool(session.selection.has_selection()).is_false()
	session.undo()
	assert_int(session.selection.mask.count()).is_equal(252)
	session.undo()
	assert_int(session.selection.mask.count()).is_equal(4)
	session.undo()
	session.undo()
	assert_bool(session.selection.has_selection()).is_false()
	session.redo()
	assert_int(session.selection.mask.count()).is_equal(256)


func test_inverting_nothing_selects_everything() -> void:
	var session: EditorSession = _session()
	session.invert_selection()
	assert_int(session.selection.mask.count()).is_equal(256)


# Clipping -----------------------------------------------------------------------

func test_tools_paint_only_inside_the_selection() -> void:
	var session: EditorSession = _session()
	_select_rect(session, Rect2i(1, 0, 2, 1))
	session.tools.select(&"line")
	_drag(session, Vector2i(0, 0), Vector2i(3, 0))
	assert_array(_rows(session, 4, 1)).is_equal([".55."])
	session.tools.select(&"fill")
	_select_rect(session, Rect2i(0, 1, 3, 1))
	_click(session, Vector2i(0, 1))
	assert_array(_rows(session, 4, 2)).is_equal([".55.", "555."])
	session.tools.select(&"eraser")
	_select_rect(session, Rect2i(2, 0, 1, 2))
	_click(session, Vector2i(2, 0))
	_click(session, Vector2i(2, 1))
	assert_array(_rows(session, 4, 2)).is_equal([".5..", "55.."])


# Floating selection ---------------------------------------------------------------

func test_move_lifts_moves_and_commits_as_one_step() -> void:
	var session: EditorSession = _session()
	_paint(session, ["12..", "34.."])
	_select_rect(session, Rect2i(0, 0, 1, 2))
	session.tools.select(&"move")
	_drag(session, Vector2i(0, 0), Vector2i(2, 0))
	assert_bool(session.is_floating()).is_true()
	assert_array(_rows(session, 4, 2)).is_equal([".21.", ".43."])
	_drag(session, Vector2i(2, 0), Vector2i(3, 1))
	assert_array(_rows(session, 4, 3)).is_equal([".2..", ".4.1", "...3"])
	var steps: int = session.undo_stack.undo_count()
	session.commit_float()
	assert_bool(session.is_floating()).is_false()
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 1)
	assert_array(_mask_rows(session.selection.mask, 4, 3)).is_equal(["....", "...#", "...#"])
	session.undo()
	assert_array(_rows(session, 4, 3)).is_equal(["12..", "34..", "...."])
	assert_array(_mask_rows(session.selection.mask, 4, 3)).is_equal(["#...", "#...", "...."])
	session.redo()
	assert_array(_rows(session, 4, 3)).is_equal([".2..", ".4.1", "...3"])


func test_cancel_and_undo_put_the_float_back() -> void:
	var session: EditorSession = _session()
	_paint(session, ["12"])
	_select_rect(session, Rect2i(0, 0, 1, 1))
	session.tools.select(&"move")
	_drag(session, Vector2i(0, 0), Vector2i(0, 3))
	session.cancel_float()
	assert_array(_rows(session, 2, 4)).is_equal(["12", "..", "..", ".."])
	_drag(session, Vector2i(0, 0), Vector2i(0, 3))
	var steps: int = session.undo_stack.undo_count()
	assert_bool(session.undo()).is_true()
	assert_bool(session.is_floating()).is_false()
	assert_int(session.undo_stack.undo_count()).is_equal(steps)
	assert_array(_rows(session, 2, 4)).is_equal(["12", "..", "..", ".."])


func test_another_tool_commits_the_float_before_painting() -> void:
	var session: EditorSession = _session()
	_paint(session, ["1"])
	_select_rect(session, Rect2i(0, 0, 1, 1))
	session.tools.select(&"move")
	_drag(session, Vector2i(0, 0), Vector2i(1, 0))
	session.tools.select(&"pencil")
	_click(session, Vector2i(1, 0))
	assert_bool(session.is_floating()).is_false()
	# The selection followed the pixels, and the pencil painted inside it.
	assert_array(_rows(session, 3, 1)).is_equal([".5."])


func test_moving_without_a_selection_moves_the_whole_layer() -> void:
	var session: EditorSession = _session()
	_paint(session, ["1.", ".2"])
	session.tools.select(&"move")
	_drag(session, Vector2i(5, 5), Vector2i(6, 5))
	session.commit_float()
	assert_array(_rows(session, 3, 2)).is_equal([".1.", "..2"])
	assert_bool(session.selection.has_selection()).is_false()


func test_float_moved_partly_off_the_canvas_is_cut_off() -> void:
	var session: EditorSession = _session()
	_paint(session, ["12"])
	_select_rect(session, Rect2i(0, 0, 2, 1))
	session.tools.select(&"move")
	_drag(session, Vector2i(0, 0), Vector2i(-1, 0))
	assert_array(_rows(session, 2, 1)).is_equal(["2."])
	session.commit_float()
	assert_array(_mask_rows(session.selection.mask, 2, 1)).is_equal(["#."])


func test_locked_and_alpha_locked_layers_do_not_float() -> void:
	var session: EditorSession = _session()
	_paint(session, ["1"])
	session.get_active_layer().alpha_lock = true
	assert_str(session.lift_selection()).is_equal(EditorSession.PROBLEM_ALPHA_LOCK)
	session.get_active_layer().alpha_lock = false
	session.get_active_layer().locked = true
	assert_str(session.lift_selection()).is_not_empty()
	assert_bool(session.is_floating()).is_false()


# Clipboard and actions -------------------------------------------------------------

func test_copy_and_paste_float_where_the_pixels_came_from() -> void:
	var session: EditorSession = _session()
	_paint(session, ["....", ".12."])
	_select_rect(session, Rect2i(1, 1, 1, 1))
	assert_str(session.copy_selection()).is_empty()
	assert_that(session.clipboard.origin).is_equal(Vector2i(1, 1))
	session.add_layer()
	assert_str(session.paste()).is_empty()
	assert_bool(session.is_floating()).is_true()
	assert_str(session.tools.active_tool.id).is_equal("move")
	_drag(session, Vector2i(1, 1), Vector2i(2, 0))
	session.commit_float()
	assert_array(_rows(session, 4, 2)).is_equal(["..1.", "...."])


func test_paste_keeps_inside_the_canvas_and_into_another_document() -> void:
	var session: EditorSession = _session()
	_paint(session, ["12"])
	_select_rect(session, Rect2i(0, 0, 2, 1))
	session.copy_selection()
	session.new_document(Vector2i(8, 8))
	assert_bool(session.clipboard.is_empty()).is_false()
	session.paste()
	session.commit_float()
	assert_array(_rows(session, 2, 1)).is_equal(["12"])
	assert_str(_session().paste()).is_equal(EditorSession.PROBLEM_EMPTY_CLIPBOARD)


func test_pasted_transparent_pixels_show_what_is_underneath() -> void:
	var session: EditorSession = _session()
	_paint(session, ["1.", "77"])
	_select_rect(session, Rect2i(0, 0, 2, 1))
	session.copy_selection()
	session.paste()
	_drag(session, Vector2i(0, 0), Vector2i(0, 1))
	session.commit_float()
	assert_array(_rows(session, 2, 2)).is_equal(["1.", "17"])


func test_cut_copies_and_clears() -> void:
	var session: EditorSession = _session()
	_paint(session, ["12"])
	_select_rect(session, Rect2i(1, 0, 1, 1))
	assert_str(session.cut_selection()).is_empty()
	assert_array(_rows(session, 2, 1)).is_equal(["1."])
	assert_int(IndexImage.get_index(session.clipboard.pixels, 0, 0)).is_equal(2)
	session.undo()
	assert_array(_rows(session, 2, 1)).is_equal(["12"])


func test_delete_fill_and_replace_respect_the_selection_and_locks() -> void:
	var session: EditorSession = _session()
	_paint(session, ["1111", "2222"])
	assert_str(session.delete_selection()).is_equal(EditorSession.PROBLEM_NO_SELECTION)
	_select_rect(session, Rect2i(0, 0, 2, 2))
	session.delete_selection()
	assert_array(_rows(session, 4, 2)).is_equal(["..11", "..22"])
	session.fill_selection(7)
	assert_array(_rows(session, 4, 2)).is_equal(["7711", "7722"])
	session.get_active_layer().alpha_lock = true
	session.delete_selection()
	assert_array(_rows(session, 4, 2)).is_equal(["7711", "7722"])
	session.get_active_layer().alpha_lock = false
	session.replace_index(7, 3)
	assert_array(_rows(session, 4, 2)).is_equal(["3311", "3322"])
	session.deselect()
	session.replace_index(2, 4)
	assert_array(_rows(session, 4, 2)).is_equal(["3311", "3344"])


func test_flip_and_rotate_selected_pixels() -> void:
	var session: EditorSession = _session()
	_paint(session, ["12.", "3..", "..."])
	_select_rect(session, Rect2i(0, 0, 2, 2))
	session.flip_selection(true)
	assert_array(_rows(session, 3, 2)).is_equal(["21.", ".3."])
	assert_bool(session.is_floating()).is_false()
	session.undo()
	_select_rect(session, Rect2i(0, 0, 2, 1))
	session.rotate_selection(true)
	assert_array(_rows(session, 3, 3)).is_equal(["1..", "2..", "..."])
	assert_array(_mask_rows(session.selection.mask, 3, 2)).is_equal(["#..", "#.."])


func test_clipboard_exports_colours_of_selected_opaque_pixels() -> void:
	var held: Clipboard = Clipboard.new()
	var pixels: Image = IndexImage.from_indices(PackedInt32Array([1, IndexImage.EMPTY, 2]), Vector2i(3, 1))
	var mask: SelectionMask = SelectionMask.full(Vector2i(3, 1))
	mask.set_selected(2, 0, false)
	held.hold(pixels, mask, Vector2i.ZERO)
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.RED, Color.BLUE])
	var picture: Image = held.to_rgba(colors)
	assert_that(picture.get_pixel(0, 0)).is_equal(Color.RED)
	assert_float(picture.get_pixel(1, 0).a).is_equal(0.0)
	assert_float(picture.get_pixel(2, 0).a).is_equal(0.0)


func test_system_clipboard_commands_per_platform() -> void:
	assert_str(SystemClipboard.command_for("macOS", "/t/a.png", false)[0]).is_equal("osascript")
	assert_str(SystemClipboard.command_for("Windows", "C:/a.png", false)[0]).is_equal("powershell")
	assert_str(SystemClipboard.command_for("Linux", "/t/a.png", false)[0]).is_equal("xclip")
	assert_str(SystemClipboard.command_for("Linux", "/t/a.png", true)[0]).is_equal("sh")
	assert_bool(SystemClipboard.command_for("Web", "a.png", false).is_empty()).is_true()


# Crop ---------------------------------------------------------------------------

func test_crop_to_selection_keeps_the_selected_rectangle() -> void:
	var document: Document = Document.create(Vector2i(32, 32), Palette.grayscale(16))
	var session: EditorSession = EditorSession.new(document)
	session.get_active_layer().set_pixel(10, 12, 3)
	_select_rect(session, Rect2i(10, 12, 9, 8))
	assert_str(session.crop_to_selection()).is_empty()
	assert_that(document.size).is_equal(Vector2i(9, 8))
	assert_int(session.get_active_layer().get_index(0, 0)).is_equal(3)
	assert_bool(session.selection.has_selection()).is_false()
	session.undo()
	assert_that(document.size).is_equal(Vector2i(32, 32))
	_select_rect(session, Rect2i(0, 0, 4, 4))
	assert_str(session.crop_to_selection()).is_not_empty()
	assert_that(document.size).is_equal(Vector2i(32, 32))


# Marching ants -----------------------------------------------------------------------

func test_outline_edges_merge_into_runs() -> void:
	var mask: SelectionMask = SelectionMask.new(Vector2i(4, 4))
	mask.select_rect(Rect2i(1, 1, 2, 2))
	var edges: PackedVector2Array = SelectionOverlay.edges_of(mask)
	assert_int(edges.size()).is_equal(8)
	assert_bool(edges.has(Vector2(1, 1)) and edges.has(Vector2(3, 3))).is_true()
	var overlay: SelectionOverlay = auto_free(SelectionOverlay.new())
	overlay.show_mask(mask, Vector2i(5, 0))
	assert_bool(overlay.visible).is_true()
	assert_bool(overlay.get_edges().has(Vector2(6, 1))).is_true()
	overlay.show_mask(null)
	assert_bool(overlay.visible).is_false()


func test_main_screen_shows_ants_and_runs_selection_keys() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	key.command_or_control_autoremap = true
	assert_str(KeyPresses.action_of(screen, key)).is_equal("select_all")
	assert_bool(screen.handle_key(key)).is_true()
	assert_bool(screen.session.selection.has_selection()).is_true()
	assert_bool(screen.canvas_area.selection_overlay.visible).is_true()
	key.keycode = KEY_D
	screen.handle_key(key)
	assert_bool(screen.canvas_area.selection_overlay.visible).is_false()


func test_selection_shortcuts() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var expected: Dictionary[Key, String] = {
		KEY_X: "cut", KEY_C: "copy", KEY_V: "paste", KEY_D: "deselect",
	}
	for keycode: Key in expected:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = keycode
		key.pressed = true
		key.command_or_control_autoremap = true
		assert_str(KeyPresses.action_of(screen, key)).is_equal(expected[keycode])
	var invert: InputEventKey = InputEventKey.new()
	invert.keycode = KEY_I
	invert.pressed = true
	invert.command_or_control_autoremap = true
	invert.shift_pressed = true
	assert_str(KeyPresses.action_of(screen, invert)).is_equal("invert_selection")
	for plain: Key in [KEY_DELETE, KEY_BACKSPACE]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = plain
		key.pressed = true
		assert_str(KeyPresses.action_of(screen, key)).is_equal("delete")
	var enter: InputEventKey = InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	assert_str(KeyPresses.action_of(screen, enter)).is_equal("commit")
