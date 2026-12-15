extends GdUnitTestSuite
## M4 custom brush: capturing a stamp, its transforms, and painting it with
## Pencil, Line, Box and Ellipse.


func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(16, 16), Palette.grayscale(16))
	document.primary_index = 5
	document.secondary_index = 9
	return EditorSession.new(document)


## Paints rows from (`at`); "." is transparent, hex digits are indices.
func _paint(session: EditorSession, rows: Array[String], at: Vector2i = Vector2i.ZERO) -> void:
	var layer: Layer = session.get_active_layer()
	for y: int in rows.size():
		for x: int in rows[y].length():
			if rows[y][x] != ".":
				layer.set_pixel(at.x + x, at.y + y, rows[y][x].hex_to_int())


func _rows(session: EditorSession, rect: Rect2i) -> Array[String]:
	var layer: Layer = session.get_active_layer()
	var rows: Array[String] = []
	for y: int in range(rect.position.y, rect.end.y):
		var row: String = ""
		for x: int in range(rect.position.x, rect.end.x):
			row += "%x" % layer.get_index(x, y) if layer.is_opaque(x, y) else "."
		rows.append(row)
	return rows


func _stamp(rows: Array[String]) -> BrushStamp:
	var size: Vector2i = Vector2i(rows[0].length(), rows.size())
	var indices: PackedInt32Array = PackedInt32Array()
	for row: String in rows:
		for mark: String in row:
			indices.append(IndexImage.EMPTY if mark == "." else mark.hex_to_int())
	return BrushStamp.from_image(IndexImage.from_indices(indices, size))


func _stamp_rows(stamp: BrushStamp) -> Array[String]:
	var picture: Image = stamp.to_image()
	var rows: Array[String] = []
	for y: int in picture.get_height():
		var row: String = ""
		for x: int in picture.get_width():
			row += "%x" % IndexImage.get_index(picture, x, y) if IndexImage.get_coverage(picture, x, y) != 0 else "."
		rows.append(row)
	return rows


## Captures `rows` painted at the top-left corner as the brush, then clears the layer.
func _make_brush(session: EditorSession, rows: Array[String]) -> void:
	_paint(session, rows)
	var mask: SelectionMask = SelectionMask.new(session.document.size)
	mask.select_rect(Rect2i(Vector2i.ZERO, Vector2i(rows[0].length(), rows.size())))
	session.set_selection(mask, "Select")
	assert_str(session.make_brush()).is_empty()
	session.deselect()
	session.get_active_layer().set_image(IndexImage.create(session.document.size))


# Stamp --------------------------------------------------------------------------

func test_stamp_keeps_transparent_pixels_as_holes_around_the_middle() -> void:
	var stamp: BrushStamp = _stamp(["12.", "..3"])
	assert_that(stamp.size).is_equal(Vector2i(3, 2))
	assert_that(stamp.origin()).is_equal(Vector2i(-1, -1))
	assert_array(stamp.offsets()).is_equal([Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, 0)])
	assert_array(Array(stamp.indices())).is_equal([1, 2, 3])
	assert_object(_stamp(["..", ".."])).is_null()


func test_stamp_from_selection_drops_unselected_pixels() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([1, 2, 3, 4]), Vector2i(2, 2))
	var mask: SelectionMask = SelectionMask.new(Vector2i(2, 2))
	mask.set_selected(0, 0, true)
	mask.set_selected(1, 1, true)
	assert_array(_stamp_rows(BrushStamp.from_selection(picture, mask))).is_equal(["1.", ".4"])


func test_stamp_flips_and_rotates() -> void:
	var stamp: BrushStamp = _stamp(["12.", "..3"])
	assert_array(_stamp_rows(stamp.flipped(true))).is_equal([".21", "3.."])
	assert_array(_stamp_rows(stamp.flipped(false))).is_equal(["..3", "12."])
	assert_array(_stamp_rows(stamp.rotated(true))).is_equal([".1", ".2", "3."])
	assert_array(_stamp_rows(stamp.rotated(false))).is_equal([".3", "2.", "1."])


func test_stamp_doubles_and_halves() -> void:
	var stamp: BrushStamp = _stamp(["1.", ".2"])
	assert_array(_stamp_rows(stamp.doubled())).is_equal(["11..", "11..", "..22", "..22"])
	assert_array(_stamp_rows(stamp.doubled().halved())).is_equal(["1.", ".2"])
	# A one-pixel line survives halving.
	assert_array(_stamp_rows(_stamp([".", "5", ".", "5"]).halved())).is_equal(["5", "5"])
	assert_array(_stamp_rows(_stamp(["123"]).halved())).is_equal(["13"])
	var one: BrushStamp = _stamp(["7"])
	assert_object(one.halved()).is_same(one)


# Session ------------------------------------------------------------------------

func test_make_brush_captures_the_selection_and_paints_with_the_pencil() -> void:
	var session: EditorSession = _session()
	session.tools.select(&"fill")
	_make_brush(session, ["12", "3."])
	assert_int(session.brush.shape).is_equal(Brush.Shape.CUSTOM)
	assert_str(session.tools.active_tool.id).is_equal("pencil")
	session.press(Vector2i(5, 5), Tool.Ink.PRIMARY)
	session.release(Vector2i(5, 5), Tool.Ink.PRIMARY)
	assert_array(_rows(session, Rect2i(4, 4, 3, 3))).is_equal(["12.", "3..", "..."])


func test_make_brush_needs_opaque_selected_pixels() -> void:
	var session: EditorSession = _session()
	assert_str(session.make_brush()).is_equal(EditorSession.PROBLEM_NO_SELECTION)
	session.select_all()
	assert_str(session.make_brush()).is_not_empty()
	assert_object(session.brush.custom).is_null()


func test_make_brush_from_floating_pixels() -> void:
	var session: EditorSession = _session()
	_paint(session, ["4"])
	var mask: SelectionMask = SelectionMask.new(session.document.size)
	mask.set_selected(0, 0, true)
	session.set_selection(mask, "Select")
	session.tools.select(&"move")
	session.press(Vector2i.ZERO, Tool.Ink.PRIMARY)
	session.release(Vector2i.ZERO, Tool.Ink.PRIMARY)
	assert_bool(session.is_floating()).is_true()
	assert_str(session.make_brush()).is_empty()
	assert_array(_stamp_rows(session.brush.custom)).is_equal(["4"])


func test_brush_transforms_need_a_custom_brush_and_keep_it_custom() -> void:
	var session: EditorSession = _session()
	assert_str(session.flip_brush(true)).is_equal(EditorSession.PROBLEM_NO_CUSTOM_BRUSH)
	_make_brush(session, ["12"])
	session.use_builtin_brush()
	assert_int(session.brush.shape).is_equal(Brush.Shape.SQUARE)
	session.flip_brush(true)
	assert_int(session.brush.shape).is_equal(Brush.Shape.CUSTOM)
	assert_array(_stamp_rows(session.brush.custom)).is_equal(["21"])
	session.rotate_brush(true)
	assert_array(_stamp_rows(session.brush.custom)).is_equal(["2", "1"])
	session.double_brush()
	assert_that(session.brush.custom.size).is_equal(Vector2i(2, 4))
	session.halve_brush()
	assert_that(session.brush.custom.size).is_equal(Vector2i(1, 2))


func test_button_index_colours_paint_the_stamp_shape() -> void:
	var session: EditorSession = _session()
	_make_brush(session, ["1.", "23"])
	session.brush.colors = BrushSettings.Colors.BUTTON
	session.press(Vector2i(5, 5), Tool.Ink.SECONDARY)
	session.release(Vector2i(5, 5), Tool.Ink.SECONDARY)
	assert_array(_rows(session, Rect2i(4, 4, 2, 2))).is_equal(["9.", "99"])


func test_line_stamps_the_brush_at_every_point() -> void:
	var session: EditorSession = _session()
	_make_brush(session, ["1", "2"])
	session.tools.select(&"line")
	session.press(Vector2i(2, 5), Tool.Ink.PRIMARY)
	session.drag(Vector2i(4, 5))
	session.release(Vector2i(4, 5), Tool.Ink.PRIMARY)
	assert_array(_rows(session, Rect2i(1, 4, 5, 2))).is_equal([".111.", ".222."])


func test_box_and_ellipse_outlines_stamp_the_brush() -> void:
	var session: EditorSession = _session()
	_make_brush(session, ["1", "2"])
	session.tools.select(&"box")
	session.press(Vector2i(2, 3), Tool.Ink.PRIMARY)
	session.drag(Vector2i(4, 5))
	session.release(Vector2i(4, 5), Tool.Ink.PRIMARY)
	# The 3×3 border stamped clockwise from the top-left; the left column's
	# stamps land last.
	assert_array(_rows(session, Rect2i(2, 2, 3, 4))).is_equal(["111", "121", "211", "222"])
	var box: BoxTool = session.tools.get_tool(&"box") as BoxTool
	box.fill = BoxTool.Fill.FILLED_OUTLINED
	session.press(Vector2i(8, 8), Tool.Ink.PRIMARY)
	session.drag(Vector2i(12, 12))
	session.release(Vector2i(12, 12), Tool.Ink.PRIMARY)
	assert_str(_rows(session, Rect2i(10, 10, 1, 1))[0]).is_equal("5")
	session.tools.select(&"ellipse")
	session.press(Vector2i(0, 12), Tool.Ink.PRIMARY)
	session.drag(Vector2i(2, 14))
	session.release(Vector2i(2, 14), Tool.Ink.PRIMARY)
	var painted: int = 0
	for row: String in _rows(session, Rect2i(0, 11, 4, 5)):
		painted += row.length() - row.count(".")
	assert_int(painted).is_greater(4)


func test_custom_brush_clips_to_the_selection() -> void:
	var session: EditorSession = _session()
	_make_brush(session, ["12"])
	var mask: SelectionMask = SelectionMask.new(session.document.size)
	mask.set_selected(5, 5, true)
	session.set_selection(mask, "Select")
	session.press(Vector2i(5, 5), Tool.Ink.PRIMARY)
	session.release(Vector2i(5, 5), Tool.Ink.PRIMARY)
	assert_array(_rows(session, Rect2i(4, 5, 2, 1))).is_equal([".2"])


func test_rectangle_path_visits_each_border_pixel_once() -> void:
	var path: Array[Vector2i] = Shapes.rectangle_path(Rect2i(0, 0, 3, 3))
	assert_array(path).is_equal([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2),
		Vector2i(1, 2), Vector2i(0, 2), Vector2i(0, 1)])
	assert_int(Shapes.rectangle_path(Rect2i(0, 0, 4, 1)).size()).is_equal(4)
	assert_int(Shapes.rectangle_path(Rect2i(0, 0, 1, 3)).size()).is_equal(3)


func test_cursor_shows_the_custom_outline_and_ctrl_b_makes_the_brush() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var session: EditorSession = screen.session
	session.get_active_layer().set_pixel(0, 0, 3)
	session.get_active_layer().set_pixel(1, 1, 3)
	session.select_all()
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_B
	key.pressed = true
	key.command_or_control_autoremap = true
	assert_bool(screen.handle_key(key)).is_true()
	assert_int(session.brush.shape).is_equal(Brush.Shape.CUSTOM)
	assert_array(Array(session.tools.active_tool.cursor_outline())).is_equal(Array(session.brush.custom.outline()))
	# Two separate pixels: two squares of four edges.
	assert_int(session.brush.custom.outline().size()).is_equal(16)
