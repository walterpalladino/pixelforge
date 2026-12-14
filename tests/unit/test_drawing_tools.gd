extends GdUnitTestSuite
## Pencil, Line, Box, Ellipse, Fill, Eraser and Eyedropper, with locks, symmetry
## and tile mode.

const P: Tool.Ink = Tool.Ink.PRIMARY
const S: Tool.Ink = Tool.Ink.SECONDARY


func _session(canvas: Vector2i = Vector2i(16, 16)) -> EditorSession:
	var document: Document = Document.create(canvas, Palette.grayscale(16))
	document.primary_index = 5
	document.secondary_index = 9
	return EditorSession.new(document)


func _layer(session: EditorSession) -> Layer:
	return session.get_active_layer()


## A stroke with the tool: press, drags through `via`, release.
func _stroke(session: EditorSession, tool_id: StringName, from: Vector2i, to: Vector2i, button: Tool.Ink = P,
		via: Array[Vector2i] = []) -> void:
	assert_bool(session.tools.select(tool_id)).is_true()
	session.press(from, button)
	for point: Vector2i in via:
		session.drag(point)
	session.release(to, button)


func _click(session: EditorSession, tool_id: StringName, at: Vector2i, button: Tool.Ink = P) -> void:
	_stroke(session, tool_id, at, at, button)


## Rows of the layer inside `area`: '.' for transparent, else the index in hex.
func _rows(layer: Layer, area: Rect2i) -> Array[String]:
	var rows: Array[String] = []
	for y: int in range(area.position.y, area.end.y):
		var row: String = ""
		for x: int in range(area.position.x, area.end.x):
			row += "%x" % layer.get_index(x, y) if layer.is_opaque(x, y) else "."
		rows.append(row)
	return rows


## Fills the layer from rows like _rows() gives, starting at the top left.
func _draw_rows(layer: Layer, rows: Array[String]) -> void:
	for y: int in rows.size():
		for x: int in rows[y].length():
			var letter: String = rows[y][x]
			if letter != ".":
				layer.set_pixel(x, y, letter.hex_to_int())


func _opaque(layer: Layer) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y: int in layer.get_size().y:
		for x: int in layer.get_size().x:
			if layer.is_opaque(x, y):
				found.append(Vector2i(x, y))
	return found


## The smallest rectangle around the opaque pixels.
func _bounds(layer: Layer) -> Rect2i:
	var found: Array[Vector2i] = _opaque(layer)
	var box: Rect2i = Rect2i(found[0], Vector2i.ZERO)
	for pixel: Vector2i in found:
		box = box.expand(pixel)
	box.size += Vector2i.ONE
	return box


func _sorted(pixels: Array[Vector2i]) -> Array[Vector2i]:
	var unique: Array[Vector2i] = []
	for pixel: Vector2i in pixels:
		if not unique.has(pixel):
			unique.append(pixel)
	unique.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return unique


# Tool set -----------------------------------------------------------------------

func test_every_tool_has_its_key() -> void:
	var session: EditorSession = _session()
	var keys: Dictionary[Key, StringName] = {KEY_B: &"pencil", KEY_L: &"line", KEY_R: &"box", KEY_O: &"ellipse",
		KEY_G: &"fill", KEY_E: &"eraser", KEY_I: &"eyedropper"}
	for key: Key in keys:
		assert_bool(session.tools.select_by_key(key)).is_true()
		assert_str(session.tools.active_tool.id).is_equal(keys[key])


# Pencil -------------------------------------------------------------------------

func test_pencil_sizes_and_shapes() -> void:
	var session: EditorSession = _session()
	session.brush.size = 3
	_click(session, &"pencil", Vector2i(5, 5))
	assert_array(_rows(_layer(session), Rect2i(3, 3, 5, 5))).is_equal([".....", ".555.", ".555.", ".555.", "....."])
	session.undo()
	session.brush.shape = Brush.Shape.ROUND
	_click(session, &"pencil", Vector2i(5, 5))
	assert_array(_rows(_layer(session), Rect2i(3, 3, 5, 5))).is_equal([".....", "..5..", ".555.", "..5..", "....."])


func test_wide_strokes_cover_every_stamp_along_the_path() -> void:
	var session: EditorSession = _session()
	session.brush.size = 4
	session.brush.shape = Brush.Shape.ROUND
	_stroke(session, &"pencil", Vector2i(3, 3), Vector2i(12, 9), P, [Vector2i(10, 4)])
	var expected: Array[Vector2i] = []
	var path: Array[Vector2i] = Bresenham.line(Vector2i(3, 3), Vector2i(10, 4))
	path.append_array(Bresenham.line(Vector2i(10, 4), Vector2i(12, 9)))
	for point: Vector2i in path:
		expected.append_array(Brush.stamp(Brush.Shape.ROUND, 4, point))
	assert_array(_opaque(_layer(session))).is_equal(_sorted(expected))
	assert_int(session.undo_stack.undo_count()).is_equal(1)


func test_pencil_dithers_with_the_other_index() -> void:
	var session: EditorSession = _session()
	session.brush.size = 4
	session.brush.style = Dither.Style.CHECKER
	_click(session, &"pencil", Vector2i(4, 4))
	assert_array(_rows(_layer(session), Rect2i(2, 2, 4, 4))).is_equal(["5959", "9595", "5959", "9595"])
	# The right button swaps the two.
	_click(session, &"pencil", Vector2i(4, 4), S)
	assert_array(_rows(_layer(session), Rect2i(2, 2, 4, 4))).is_equal(["9595", "5959", "9595", "5959"])


func test_spray_follows_the_density() -> void:
	var session: EditorSession = _session()
	session.brush.size = 8
	session.brush.style = Dither.Style.SPRAY
	session.brush.density = 0
	_click(session, &"pencil", Vector2i(8, 8))
	assert_array(_opaque(_layer(session))).is_empty()
	assert_int(session.undo_stack.undo_count()).is_equal(0)
	session.brush.density = 100
	_click(session, &"pencil", Vector2i(8, 8))
	assert_int(_opaque(_layer(session)).size()).is_equal(64)
	session.undo()
	session.brush.density = 40
	_click(session, &"pencil", Vector2i(8, 8))
	assert_int(_opaque(_layer(session)).size()).is_between(8, 48)


func test_pixel_perfect_strokes_lose_their_corners() -> void:
	var session: EditorSession = _session()
	session.brush.pixel_perfect = true
	_stroke(session, &"pencil", Vector2i(0, 0), Vector2i(3, 2), P,
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2)])
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 2)])
	# Only 1-pixel brushes are filtered.
	session.undo()
	session.brush.size = 2
	_stroke(session, &"pencil", Vector2i(4, 4), Vector2i(5, 5), P, [Vector2i(5, 4)])
	assert_int(_opaque(_layer(session)).size()).is_equal(8)


func test_pixel_perfect_click_paints_its_pixel() -> void:
	var session: EditorSession = _session()
	session.brush.pixel_perfect = true
	_click(session, &"pencil", Vector2i(7, 7))
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(7, 7)])


# Line ---------------------------------------------------------------------------

func test_line_follows_the_pointer_and_keeps_only_the_last_preview() -> void:
	var session: EditorSession = _session()
	_stroke(session, &"line", Vector2i(1, 1), Vector2i(5, 9), P, [Vector2i(14, 3), Vector2i(2, 12)])
	assert_array(_opaque(_layer(session))).is_equal(_sorted(Bresenham.line(Vector2i(1, 1), Vector2i(5, 9))))
	assert_int(session.undo_stack.undo_count()).is_equal(1)
	session.undo()
	assert_array(_opaque(_layer(session))).is_empty()


func test_line_preview_shows_while_dragging() -> void:
	var session: EditorSession = _session()
	session.tools.select(&"line")
	session.press(Vector2i(0, 0), P)
	session.drag(Vector2i(3, 0))
	assert_int(_opaque(_layer(session)).size()).is_equal(4)
	session.drag(Vector2i(0, 2))
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)])
	session.tools.cancel()
	assert_array(_opaque(_layer(session))).is_empty()


func test_shift_snaps_lines_even_mid_drag() -> void:
	var session: EditorSession = _session()
	session.tools.select(&"line")
	session.press(Vector2i(2, 2), P)
	session.drag(Vector2i(12, 3))
	session.tools.set_modifiers(true, false)
	assert_array(_opaque(_layer(session))).is_equal(_sorted(Bresenham.line(Vector2i(2, 2), Vector2i(12, 2))))
	session.release(Vector2i(12, 3), P)
	assert_int(_opaque(_layer(session)).size()).is_equal(11)


func test_wide_lines_use_the_brush() -> void:
	var session: EditorSession = _session()
	session.brush.size = 3
	_stroke(session, &"line", Vector2i(3, 3), Vector2i(12, 7))
	var expected: Array[Vector2i] = []
	for point: Vector2i in Bresenham.line(Vector2i(3, 3), Vector2i(12, 7)):
		expected.append_array(Brush.stamp(Brush.Shape.SQUARE, 3, point))
	assert_array(_opaque(_layer(session))).is_equal(_sorted(expected))


# Box and Ellipse ----------------------------------------------------------------

func test_box_fills() -> void:
	var session: EditorSession = _session()
	var area: Rect2i = Rect2i(1, 1, 7, 6)
	_stroke(session, &"box", Vector2i(6, 5), Vector2i(2, 2))
	assert_array(_rows(_layer(session), area)).is_equal(
		[".......", ".55555.", ".5...5.", ".5...5.", ".55555.", "......."])
	session.undo()
	var box: BoxTool = session.tools.get_tool(&"box") as BoxTool
	box.fill = BoxTool.Fill.FILLED_OUTLINED
	_stroke(session, &"box", Vector2i(2, 2), Vector2i(6, 5))
	assert_array(_rows(_layer(session), area)).is_equal(
		[".......", ".99999.", ".95559.", ".95559.", ".99999.", "......."])
	session.undo()
	box.fill = BoxTool.Fill.FILLED
	_stroke(session, &"box", Vector2i(2, 2), Vector2i(6, 5), S)
	assert_array(_rows(_layer(session), area)).is_equal(
		[".......", ".99999.", ".99999.", ".99999.", ".99999.", "......."])


func test_box_line_width_is_the_brush_size() -> void:
	var session: EditorSession = _session()
	session.brush.size = 2
	_stroke(session, &"box", Vector2i(0, 0), Vector2i(5, 5))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 6, 6))).is_equal(
		["555555", "555555", "55..55", "55..55", "555555", "555555"])


func test_shift_and_alt_during_the_drag_make_a_centred_square() -> void:
	var session: EditorSession = _session()
	session.tools.select(&"box")
	session.press(Vector2i(8, 8), P)
	session.drag(Vector2i(10, 9))
	assert_that(_bounds(_layer(session))).is_equal(Rect2i(8, 8, 3, 2))
	session.tools.set_modifiers(true, true)
	assert_that(_bounds(_layer(session))).is_equal(Rect2i(6, 6, 5, 5))
	session.tools.set_modifiers(false, false)
	session.release(Vector2i(10, 9), P)
	assert_that(_bounds(_layer(session))).is_equal(Rect2i(8, 8, 3, 2))


func test_ellipses_match_the_rasterizer() -> void:
	var session: EditorSession = _session()
	_stroke(session, &"ellipse", Vector2i(2, 3), Vector2i(9, 6))
	var rect: Rect2i = Rect2i(2, 3, 8, 4)
	var points: Array[Vector2i] = Shapes.ellipse_points(rect)
	assert_array(_opaque(_layer(session))).is_equal(_sorted(points))
	session.undo()
	(session.tools.get_tool(&"ellipse") as EllipseTool).fill = EllipseTool.Fill.FILLED
	_stroke(session, &"ellipse", Vector2i(2, 3), Vector2i(9, 6))
	assert_array(_rows(_layer(session), rect)).is_equal(["..5555..", "55555555", "55555555", "..5555.."])


func test_shift_makes_circles() -> void:
	var session: EditorSession = _session()
	session.tools.set_modifiers(true, false)
	_stroke(session, &"ellipse", Vector2i(1, 1), Vector2i(8, 4))
	assert_that(_bounds(_layer(session))).is_equal(Rect2i(1, 1, 8, 8))


# Fill ---------------------------------------------------------------------------

const WALLS: Array[String] = [
	"........",
	".3333...",
	".3..3...",
	".3..3...",
	".3333...",
	"........",
]


func test_contiguous_and_global_fills() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), WALLS)
	_click(session, &"fill", Vector2i(2, 2))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 8, 6))).is_equal(
		["........", ".3333...", ".3553...", ".3553...", ".3333...", "........"])
	_click(session, &"fill", Vector2i(1, 1), S)
	assert_array(_rows(_layer(session), Rect2i(0, 1, 8, 1))).is_equal([".9999..."])
	session.undo()
	session.undo()
	(session.tools.get_tool(&"fill") as FillTool).region = 1
	_click(session, &"fill", Vector2i(0, 0))
	# Every transparent pixel, inside the walls too.
	assert_int(_opaque(_layer(session)).size()).is_equal(64)


func test_dithered_fill() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	(session.tools.get_tool(&"fill") as FillTool).style = FillTool.Style.CHECKER
	_click(session, &"fill", Vector2i(3, 3))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 4, 2))).is_equal(["5959", "9595"])


func test_range_gradient_fill_runs_between_the_two_indices() -> void:
	var session: EditorSession = _session()
	(session.tools.get_tool(&"fill") as FillTool).style = FillTool.Style.LINEAR_GRADIENT
	_stroke(session, &"fill", Vector2i(0, 4), Vector2i(15, 4), P, [Vector2i(3, 9)])
	var layer: Layer = _layer(session)
	var used: Dictionary[int, bool] = {}
	for y: int in 16:
		assert_int(layer.get_index(0, y)).is_equal(5)
		assert_int(layer.get_index(15, y)).is_equal(9)
		for x: int in 16:
			used[layer.get_index(x, y)] = true
	assert_array(used.keys()).contains_exactly_in_any_order([5, 6, 7, 8, 9])
	assert_int(session.undo_stack.undo_count()).is_equal(1)


func test_fill_outside_the_canvas_does_nothing() -> void:
	var session: EditorSession = _session()
	_click(session, &"fill", Vector2i(-3, 4))
	assert_array(_opaque(_layer(session))).is_empty()
	assert_int(session.undo_stack.undo_count()).is_equal(0)


# Eraser -------------------------------------------------------------------------

func test_eraser_clears_coverage() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), ["5959", "5959"])
	_stroke(session, &"eraser", Vector2i(0, 0), Vector2i(2, 0))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 4, 2))).is_equal(["...9", "5959"])
	assert_int(_layer(session).get_image().get_pixel(0, 0).r8).is_equal(0)


func test_eraser_can_erase_only_the_button_index() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), ["5959", "5959"])
	var eraser: EraserTool = session.tools.get_tool(&"eraser") as EraserTool
	eraser.only_button_index = true
	eraser.brush.size = 8
	_click(session, &"eraser", Vector2i(2, 2))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 4, 2))).is_equal([".9.9", ".9.9"])
	_click(session, &"eraser", Vector2i(2, 2), S)
	assert_array(_opaque(_layer(session))).is_empty()


# Eyedropper ---------------------------------------------------------------------

func test_eyedropper_picks_the_top_visible_index() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	var document: Document = session.document
	_draw_rows(document.get_layer(0), ["3", "3"])
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	top.set_pixel(0, 0, 12)
	_click(session, &"eyedropper", Vector2i(0, 0))
	assert_int(document.primary_index).is_equal(12)
	_click(session, &"eyedropper", Vector2i(0, 1), S)
	assert_int(document.secondary_index).is_equal(3)
	top.visible = false
	_click(session, &"eyedropper", Vector2i(0, 0))
	assert_int(document.primary_index).is_equal(3)
	# Transparent everywhere: nothing changes.
	_click(session, &"eyedropper", Vector2i(5, 5))
	assert_int(document.primary_index).is_equal(3)
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_alt_picks_with_any_tool() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), ["c"])
	session.tools.select(&"box")
	session.tools.set_modifiers(false, true)
	assert_str(session.tools.tool_for_press().id).is_equal("eyedropper")
	session.press(Vector2i(0, 0), P)
	session.release(Vector2i(3, 3), P)
	assert_int(session.document.primary_index).is_equal(12)
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(0, 0)])
	assert_str(session.tools.active_tool.id).is_equal("box")


# Locks --------------------------------------------------------------------------

func test_locked_layers_refuse_every_tool() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), ["33", "33"])
	_layer(session).locked = true
	var before: Array[String] = _rows(_layer(session), Rect2i(0, 0, 8, 8))
	for tool_id: StringName in [&"pencil", &"line", &"box", &"ellipse", &"fill", &"eraser"]:
		_stroke(session, tool_id, Vector2i(0, 0), Vector2i(5, 5))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 8, 8))).is_equal(before)
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_alpha_lock_paints_only_over_opaque_pixels() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), ["33..", "33.."])
	_layer(session).alpha_lock = true
	(session.tools.get_tool(&"box") as BoxTool).fill = BoxTool.Fill.FILLED
	_stroke(session, &"box", Vector2i(0, 0), Vector2i(3, 1))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 4, 2))).is_equal(["55..", "55.."])
	_stroke(session, &"eraser", Vector2i(0, 0), Vector2i(3, 0))
	_click(session, &"fill", Vector2i(3, 0))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 4, 2))).is_equal(["55..", "55.."])
	_click(session, &"fill", Vector2i(0, 0), S)
	assert_array(_rows(_layer(session), Rect2i(0, 0, 4, 2))).is_equal(["99..", "99.."])


# Symmetry -----------------------------------------------------------------------

func test_symmetry_axis_starts_in_the_middle_and_stays_on_the_canvas() -> void:
	var session: EditorSession = _session(Vector2i(20, 10))
	assert_that(session.symmetry.axis).is_equal(Vector2(10, 5))
	session.set_symmetry_axis(Vector2(3.3, 40))
	assert_that(session.symmetry.axis).is_equal(Vector2(3.5, 10))
	session.new_document(Vector2i(32, 16))
	assert_that(session.symmetry.axis).is_equal(Vector2(16, 8))
	session.set_symmetry_axis(Vector2(1, 1))
	session.resize_canvas(Vector2i(64, 64), Vector2i.ZERO)
	assert_that(session.symmetry.axis).is_equal(Vector2(32, 32))


func test_symmetry_mirrors_strokes() -> void:
	var session: EditorSession = _session()
	session.set_symmetry_mode(Symmetry.Mode.HORIZONTAL)
	_click(session, &"pencil", Vector2i(3, 4))
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(3, 4), Vector2i(12, 4)])
	session.undo()
	session.set_symmetry_mode(Symmetry.Mode.BOTH)
	_stroke(session, &"box", Vector2i(1, 1), Vector2i(2, 2))
	assert_int(_opaque(_layer(session)).size()).is_equal(16)
	assert_bool(_layer(session).is_opaque(14, 14)).is_true()
	session.undo()
	session.set_symmetry_mode(Symmetry.Mode.VERTICAL)
	_stroke(session, &"line", Vector2i(0, 0), Vector2i(15, 0))
	assert_int(_opaque(_layer(session)).size()).is_equal(32)


func test_symmetry_mirrors_fills_and_erasing_but_not_picking() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	_draw_rows(_layer(session), ["3333....", "3333...."])
	session.set_symmetry_mode(Symmetry.Mode.HORIZONTAL)
	_click(session, &"fill", Vector2i(0, 0))
	assert_array(_rows(_layer(session), Rect2i(0, 0, 8, 2))).is_equal(["55555555", "55555555"])
	_click(session, &"eraser", Vector2i(0, 1))
	assert_array(_rows(_layer(session), Rect2i(0, 1, 8, 1))).is_equal([".555555."])
	_click(session, &"eyedropper", Vector2i(1, 1), S)
	assert_int(session.document.secondary_index).is_equal(5)


# Tile mode ----------------------------------------------------------------------

func test_tile_mode_wraps_every_tool() -> void:
	var session: EditorSession = _session()
	session.tile_mode = true
	_stroke(session, &"line", Vector2i(14, 3), Vector2i(17, 3))
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(0, 3), Vector2i(1, 3), Vector2i(14, 3), Vector2i(15, 3)])
	session.undo()
	_stroke(session, &"box", Vector2i(-1, -1), Vector2i(0, 0))
	assert_array(_opaque(_layer(session))).is_equal([Vector2i(0, 0), Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15)])
	_click(session, &"fill", Vector2i(-8, 20), S)
	assert_int(_layer(session).get_index(8, 4)).is_equal(9)
	_click(session, &"eyedropper", Vector2i(16, 16))
	assert_int(session.document.primary_index).is_equal(5)


# Block writes -------------------------------------------------------------------

func test_block_writes_match_pixel_by_pixel_painting() -> void:
	# Alpha lock forces pixel-by-pixel painting; on a fully opaque layer it paints
	# the same pixels, so both paths can be compared. (Where a row overlaps its own
	# mirror image the two paths may differ in which copy wins; this one does not.)
	for mode: Symmetry.Mode in [Symmetry.Mode.NONE, Symmetry.Mode.HORIZONTAL, Symmetry.Mode.BOTH]:
		for wrap: bool in [false, true]:
			var results: Array[String] = []
			for locked_alpha: bool in [false, true]:
				var session: EditorSession = _session(Vector2i(12, 10))
				var layer: Layer = _layer(session)
				layer.get_image().fill(IndexImage.encode(1, IndexImage.OPAQUE))
				layer.alpha_lock = locked_alpha
				session.tile_mode = wrap
				session.set_symmetry_mode(mode)
				session.set_symmetry_axis(Vector2(3, 3))
				var stroke: PixelStroke = PixelStroke.new(layer, wrap)
				stroke.symmetry = session.symmetry
				stroke.paint_run(Rect2i(-2, 1, 4, 3), 7)
				stroke.paint_row(Vector2i(10, 8), PackedByteArray([2, 3, 4, 6]))
				results.append("\n".join(_rows(layer, Rect2i(0, 0, 12, 10))))
			assert_str(results[0]).override_failure_message("mode %d wrap %s:\n%s\n\n%s" % [mode, wrap,
				results[0], results[1]]).is_equal(results[1])


func test_strokes_that_change_nothing_leave_no_undo_step() -> void:
	var session: EditorSession = _session(Vector2i(8, 8))
	(session.tools.get_tool(&"box") as BoxTool).fill = BoxTool.Fill.FILLED
	_stroke(session, &"box", Vector2i(0, 0), Vector2i(7, 7))
	_stroke(session, &"box", Vector2i(1, 1), Vector2i(3, 3))
	_click(session, &"fill", Vector2i(2, 2))
	assert_int(session.undo_stack.undo_count()).is_equal(1)
