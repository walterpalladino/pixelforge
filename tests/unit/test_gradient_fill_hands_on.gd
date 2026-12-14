extends GdUnitTestSuite
## The range gradient fill used the way a person uses it (M2-25): pick the two
## ends of the range in the palette strip, choose the Fill tool's gradient style,
## then press, drag and release on the canvas. Also the guide drawn while
## dragging (M2-24).

const FIRST: int = 4
const LAST: int = 12
const SIZE: Vector2i = Vector2i(64, 32)

var _screen: MainScreen = null


func before_test() -> void:
	_screen = auto_free(MainScreen.new())
	# In the tree, so the rows of a rebuilt options panel get freed.
	add_child(_screen)
	_screen.session.new_document(SIZE, null, Palette.grayscale(32))
	var swatches: PaletteStrip.Swatches = _screen.palette_strip.swatches
	swatches.size = Vector2(256.0, 16.0)
	swatches.fit()
	_pick(swatches, FIRST, MOUSE_BUTTON_LEFT)
	_pick(swatches, LAST, MOUSE_BUTTON_RIGHT)
	_screen.session.tools.select(&"fill")


func _pick(swatches: PaletteStrip.Swatches, index: int, button: MouseButton) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = swatches.cell_rect(index).get_center()
	swatches._gui_input(event)


func _style(style: FillTool.Style) -> void:
	(_screen.session.tools.get_tool(&"fill") as FillTool).style = style


func _press_drag(from: Vector2i, to: Vector2i, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var area: CanvasArea = _screen.canvas_area
	area.pointer_pressed.emit(from, button)
	area.pointer_dragged.emit((from + to) / 2)
	area.pointer_dragged.emit(to)


func _release(at: Vector2i, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_screen.canvas_area.pointer_released.emit(at, button)


func _fill(from: Vector2i, to: Vector2i, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_press_drag(from, to, button)
	_release(to, button)


func _layer() -> Layer:
	return _screen.session.get_active_layer()


## Every index on the layer within `area` (the whole layer by default), sorted.
func _used(area: Rect2i = Rect2i(Vector2i.ZERO, SIZE)) -> Array[int]:
	var seen: Dictionary[int, bool] = {}
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			seen[_layer().get_index(x, y)] = true
	var used: Array[int] = seen.keys()
	used.sort()
	return used


func _whole_run() -> Array[int]:
	var run: Array[int] = []
	for index: int in range(FIRST, LAST + 1):
		run.append(index)
	return run


func test_strip_picks_the_ends_of_the_range() -> void:
	assert_int(_screen.session.document.primary_index).is_equal(FIRST)
	assert_int(_screen.session.document.secondary_index).is_equal(LAST)


func test_linear_fill_between_two_points_uses_the_whole_run_and_nothing_else() -> void:
	_style(FillTool.Style.LINEAR_GRADIENT)
	_fill(Vector2i(0, 10), Vector2i(63, 10))
	assert_array(_used()).is_equal(_whole_run())
	for y: int in SIZE.y:
		assert_int(_layer().get_index(0, y)).is_equal(FIRST)
		assert_int(_layer().get_index(63, y)).is_equal(LAST)
	# Indices only grow along the drag. The 4×4 Bayer dither mixes each column a
	# little differently, so compare blocks of four columns.
	var previous: float = -1.0
	for block: int in range(0, SIZE.x, 4):
		var total: float = 0.0
		for x: int in range(block, block + 4):
			for y: int in SIZE.y:
				total += _layer().get_index(x, y)
		assert_float(total).is_greater_equal(previous)
		previous = total
	assert_int(_screen.session.undo_stack.undo_count()).is_equal(1)


func test_right_button_reverses_the_run() -> void:
	_style(FillTool.Style.LINEAR_GRADIENT)
	_fill(Vector2i(0, 10), Vector2i(63, 10), MOUSE_BUTTON_RIGHT)
	assert_array(_used()).is_equal(_whole_run())
	assert_int(_layer().get_index(0, 5)).is_equal(LAST)
	assert_int(_layer().get_index(63, 5)).is_equal(FIRST)


func test_radial_fill_reaches_the_last_index_at_the_radius() -> void:
	_style(FillTool.Style.RADIAL_GRADIENT)
	_fill(Vector2i(32, 16), Vector2i(48, 16))
	assert_array(_used()).is_equal(_whole_run())
	assert_int(_layer().get_index(32, 16)).is_equal(FIRST)
	# Past the radius: the last index, all the way out.
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(63, 0), Vector2i(0, 31), Vector2i(63, 31)]:
		assert_int(_layer().get_index(corner.x, corner.y)).is_equal(LAST)
	# The radius is the same in every direction.
	assert_int(_layer().get_index(32 - 16, 16)).is_equal(LAST)
	assert_int(_layer().get_index(32, 16 - 16)).is_equal(LAST)


func test_guide_follows_the_drag_and_hides_on_release() -> void:
	var guide: GradientGuide = _screen.canvas_area.gradient_guide
	_style(FillTool.Style.LINEAR_GRADIENT)
	assert_bool(guide.visible).is_false()
	_press_drag(Vector2i(2, 3), Vector2i(40, 20))
	assert_bool(guide.visible).is_true()
	assert_bool(guide.radial).is_false()
	assert_that(guide.points).is_equal(PackedVector2Array([Vector2(2.5, 3.5), Vector2(40.5, 20.5)]))
	_screen.canvas_area.pointer_dragged.emit(Vector2i(50, 3))
	assert_that(guide.points[1]).is_equal(Vector2(50.5, 3.5))
	_release(Vector2i(50, 3))
	assert_bool(guide.visible).is_false()
	_style(FillTool.Style.RADIAL_GRADIENT)
	_press_drag(Vector2i(32, 16), Vector2i(42, 16))
	assert_bool(guide.radial).is_true()
	assert_int(guide.circle_on_screen().size()).is_equal(GradientGuide.CIRCLE_SEGMENTS + 1)
	_release(Vector2i(42, 16))


func test_escape_abandons_the_fill_and_hides_the_guide() -> void:
	_style(FillTool.Style.LINEAR_GRADIENT)
	_press_drag(Vector2i(0, 0), Vector2i(63, 0))
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	assert_bool(_screen.handle_key(escape)).is_true()
	assert_bool(_screen.canvas_area.gradient_guide.visible).is_false()
	assert_bool(_screen.session.tools.is_busy()).is_false()
	assert_int(_layer().get_index(0, 0)).is_equal(0)
	assert_bool(_layer().get_image().get_pixel(0, 0).g8 == 0).is_true()
	assert_int(_screen.session.undo_stack.undo_count()).is_equal(0)
	# The button's release after Esc does nothing.
	_release(Vector2i(63, 0))
	assert_int(_screen.session.undo_stack.undo_count()).is_equal(0)


func test_no_guide_for_other_fills_or_tools() -> void:
	var guide: GradientGuide = _screen.canvas_area.gradient_guide
	_style(FillTool.Style.BAYER_4)
	_press_drag(Vector2i(2, 3), Vector2i(40, 20))
	assert_bool(guide.visible).is_false()
	_release(Vector2i(40, 20))
	_style(FillTool.Style.LINEAR_GRADIENT)
	# A press off the canvas fills nothing, so there is nothing to guide.
	_press_drag(Vector2i(-5, 3), Vector2i(40, 20))
	assert_bool(guide.visible).is_false()
	_release(Vector2i(40, 20))
	_screen.session.tools.select(&"pencil")
	_press_drag(Vector2i(2, 3), Vector2i(40, 20))
	assert_bool(guide.visible).is_false()
	_release(Vector2i(40, 20))


func test_symmetry_mirrors_the_gradient() -> void:
	# A wall down the middle: the fill stays in the left half, its mirror in the right.
	for y: int in SIZE.y:
		_layer().set_pixel(31, y, 1)
		_layer().set_pixel(32, y, 1)
	_screen.session.set_symmetry_mode(Symmetry.Mode.HORIZONTAL)
	_style(FillTool.Style.LINEAR_GRADIENT)
	_fill(Vector2i(0, 8), Vector2i(30, 8))
	assert_array(_used(Rect2i(0, 0, 31, SIZE.y))).is_equal(_whole_run())
	for y: int in SIZE.y:
		for x: int in 31:
			assert_int(_layer().get_index(63 - x, y)).is_equal(_layer().get_index(x, y))
	assert_int(_layer().get_index(31, 0)).is_equal(1)


func test_tile_mode_starts_from_the_wrapped_point() -> void:
	_screen.session.tile_mode = true
	_style(FillTool.Style.LINEAR_GRADIENT)
	# Pressed in the tile to the right: the same as pressing at (6, 5).
	_press_drag(Vector2i(70, 5), Vector2i(120, 5))
	assert_that(_screen.canvas_area.gradient_guide.points) \
		.is_equal(PackedVector2Array([Vector2(6.5, 5.5), Vector2(56.5, 5.5)]))
	_release(Vector2i(120, 5))
	assert_array(_used()).is_equal(_whole_run())
	for y: int in SIZE.y:
		assert_int(_layer().get_index(6, y)).is_equal(FIRST)
		assert_int(_layer().get_index(57, y)).is_equal(LAST)


func _blank() -> bool:
	return _used() == [0] and _layer().get_image().get_pixel(5, 5).g8 == 0


func test_holding_still_paints_nothing_yet() -> void:
	_style(FillTool.Style.LINEAR_GRADIENT)
	var area: CanvasArea = _screen.canvas_area
	area.pointer_pressed.emit(Vector2i(10, 10), MOUSE_BUTTON_LEFT)
	# Pressed and held: only the start marker shows.
	assert_bool(_blank()).is_true()
	assert_bool(area.gradient_guide.visible).is_true()
	assert_that(area.gradient_guide.points).is_equal(PackedVector2Array([Vector2(10.5, 10.5), Vector2(10.5, 10.5)]))
	# A wobble of a pixel is not a gradient yet.
	area.pointer_dragged.emit(Vector2i(11, 10))
	area.pointer_dragged.emit(Vector2i(11, 11))
	assert_bool(_blank()).is_true()
	# Then the real drag, after holding: the same fill as a quick drag.
	area.pointer_dragged.emit(Vector2i(63, 10))
	_release(Vector2i(63, 10))
	var held: PackedByteArray = _layer().get_image().get_data()
	_screen.session.undo()
	_fill(Vector2i(10, 10), Vector2i(63, 10))
	assert_that(_layer().get_image().get_data()).is_equal(held)
	assert_array(_used()).is_equal(_whole_run())


func test_release_without_a_drag_leaves_the_layer_alone() -> void:
	for style: FillTool.Style in [FillTool.Style.LINEAR_GRADIENT, FillTool.Style.RADIAL_GRADIENT]:
		_style(style)
		_screen.canvas_area.pointer_pressed.emit(Vector2i(20, 20), MOUSE_BUTTON_LEFT)
		_release(Vector2i(21, 20))
		assert_bool(_blank()).is_true()
		assert_int(_screen.session.undo_stack.undo_count()).is_equal(0)
		assert_bool(_screen.canvas_area.gradient_guide.visible).is_false()


func test_dragging_back_to_the_start_takes_the_fill_away() -> void:
	_style(FillTool.Style.RADIAL_GRADIENT)
	_press_drag(Vector2i(20, 20), Vector2i(40, 20))
	assert_bool(_blank()).is_false()
	_screen.canvas_area.pointer_dragged.emit(Vector2i(20, 21))
	assert_bool(_blank()).is_true()
	_release(Vector2i(20, 21))
	assert_int(_screen.session.undo_stack.undo_count()).is_equal(0)


func test_other_fill_styles_still_fill_on_a_click() -> void:
	_style(FillTool.Style.SOLID)
	_screen.canvas_area.pointer_pressed.emit(Vector2i(20, 20), MOUSE_BUTTON_LEFT)
	assert_array(_used()).is_equal([FIRST])
	_release(Vector2i(20, 20))
	assert_int(_screen.session.undo_stack.undo_count()).is_equal(1)


func test_a_new_gradient_over_an_old_one_replaces_all_of_it() -> void:
	_style(FillTool.Style.LINEAR_GRADIENT)
	_fill(Vector2i(0, 0), Vector2i(63, 31))
	# Click on a dithered spot of the old gradient and drag the other way.
	_fill(Vector2i(40, 20), Vector2i(0, 20))
	var fresh: PackedByteArray = _layer().get_image().get_data()
	_screen.session.undo()
	_screen.session.undo()
	_fill(Vector2i(40, 20), Vector2i(0, 20))
	assert_that(_layer().get_image().get_data()).is_equal(fresh)


func test_colours_outside_the_run_still_bound_the_gradient() -> void:
	_style(FillTool.Style.LINEAR_GRADIENT)
	_fill(Vector2i(0, 0), Vector2i(63, 0))
	# A wall of index 20 (outside 4–12) splits the old gradient in two.
	for y: int in SIZE.y:
		_layer().set_pixel(32, y, 20)
	_fill(Vector2i(5, 5), Vector2i(31, 5), MOUSE_BUTTON_RIGHT)
	assert_int(_layer().get_index(32, 9)).is_equal(20)
	assert_int(_layer().get_index(0, 9)).is_equal(LAST)
	# The right half keeps the old gradient: its last column still ends on LAST.
	assert_int(_layer().get_index(63, 9)).is_equal(LAST)
	assert_int(_layer().get_index(33, 9)).is_not_equal(FIRST)


func test_flood_fill_run_only_counts_when_the_start_is_in_it() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([5, 6, 7, 9]), Vector2i(4, 1))
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(0, 0), true, 0, Vector2i(7, 5)))).is_equal(3)
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(0, 0), true))).is_equal(1)
	# Started on 9, outside the run 5–7: only 9 matches.
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(3, 0), true, 0, Vector2i(5, 7)))).is_equal(1)
