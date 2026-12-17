extends GdUnitTestSuite
## M7-03: strict mode. With it on, painting refuses writes that would break a
## place of the target that is right now; already broken places can be mended.
## Uses TestTarget (tests/support/test_target.gd): mode "cells" allows 2 colours
## per 8×8 cell, mode "planes" the first 8 entries.


func before_test() -> void:
	TargetProfiles.register(TestTarget.new())
	AppSettings.folder = create_temp_dir("strict")


func after_test() -> void:
	TargetProfiles.unregister(TestTarget.ID)
	AppSettings.folder = "user://"


func _session(mode: StringName = &"cells", screen: StringName = &"screen") -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(TestTarget.ID, mode, screen)).is_empty()
	session.strict = true
	return session


func _click(session: EditorSession, tool_id: StringName, index: int, pixel: Vector2i) -> void:
	session.document.primary_index = index
	session.tools.select(tool_id)
	session.press(pixel, Tool.Ink.PRIMARY)
	session.release(pixel, Tool.Ink.PRIMARY)


func _index(session: EditorSession, pixel: Vector2i) -> int:
	var layer: Layer = session.get_active_layer()
	return layer.get_index(pixel.x, pixel.y) if layer.is_opaque(pixel.x, pixel.y) else -1


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


# Rules -----------------------------------------------------------------------------

func test_the_cell_rule_refuses_only_newly_broken_cells() -> void:
	var rule: CellColorsRule = CellColorsRule.new(Vector2i(8, 8), 2)
	var shown: Dictionary[Vector2i, int] = {Vector2i(1, 1): 1}
	var at: Callable = func(x: int, y: int) -> int: return shown.get(Vector2i(x, y), 0)
	var size: Vector2i = Vector2i(16, 8)
	assert_str(rule.refusal(at, size, 0, Vector2i(3, 3), 1)).is_empty()
	assert_str(rule.refusal(at, size, 0, Vector2i(3, 3), 2)).is_equal("Cell: 3 colours, 2 allowed.")
	# Painting over the only 1 swaps colours: still 2.
	assert_str(rule.refusal(at, size, 0, Vector2i(1, 1), 2)).is_empty()
	# Another cell is judged on its own.
	assert_str(rule.refusal(at, size, 0, Vector2i(9, 1), 2)).is_empty()
	# A cell already broken can be painted.
	shown[Vector2i(2, 2)] = 2
	assert_str(rule.refusal(at, size, 0, Vector2i(3, 3), 3)).is_empty()


func test_the_palette_limit_refuses_entries_past_it() -> void:
	var rule: IndexLimitRule = IndexLimitRule.new(8)
	var shown: Callable = func(_x: int, _y: int) -> int: return 0
	var size: Vector2i = Vector2i(16, 4)
	assert_str(rule.refusal(shown, size, 0, Vector2i(2, 1), 9)).is_equal("Uses entries past the first 8.")
	assert_str(rule.refusal(shown, size, 0, Vector2i(2, 1), 7)).is_empty()


func test_the_cell_judge_agrees_with_checking_each_write() -> void:
	# The judge keeps counts through the stroke; the rule's refusal() counts the
	# cell afresh each time. Random writes, with a free background too.
	for free: bool in [false, true]:
		var rule: CellColorsRule = CellColorsRule.new(Vector2i(4, 2), 2, free)
		var size: Vector2i = Vector2i(10, 5)
		var shown: Dictionary[Vector2i, int] = {}
		var at: Callable = func(x: int, y: int) -> int: return shown.get(Vector2i(x, y), 0)
		var judge: RuleJudge = rule.judge(at, size, 0)
		var random: RandomNumberGenerator = RandomNumberGenerator.new()
		random.seed = 7
		for step: int in 2000:
			var pixel: Vector2i = Vector2i(random.randi_range(0, size.x - 1), random.randi_range(0, size.y - 1))
			var index: int = random.randi_range(0, 3)
			var expected: String = rule.refusal(at, size, 0, pixel, index)
			assert_str(judge.refusal(pixel, index)).is_equal(expected)
			# Some writes go through regardless, as if from an unguarded edit
			# followed by forget(), so broken cells come up too.
			var forced: bool = random.randi_range(0, 9) == 0
			if expected.is_empty() or forced:
				var old: int = at.call(pixel.x, pixel.y)
				shown[pixel] = index
				if forced:
					judge.forget()
				else:
					judge.wrote(pixel, old, index)


# Painting ---------------------------------------------------------------------------

func test_strict_mode_is_off_until_turned_on() -> void:
	var session: EditorSession = _session()
	session.strict = false
	_click(session, &"pencil", 1, Vector2i(1, 1))
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_int(_index(session, Vector2i(2, 2))).is_equal(2)
	assert_int(session.clashes.count()).is_equal(1)


func test_the_pencil_refuses_a_third_colour_in_a_cell() -> void:
	var session: EditorSession = _session()
	var refusals: Array[String] = []
	session.strict_refused.connect(func(message: String) -> void: refusals.append(message))
	_click(session, &"pencil", 1, Vector2i(1, 1))
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_int(_index(session, Vector2i(1, 1))).is_equal(1)
	assert_int(_index(session, Vector2i(2, 2))).is_equal(-1)
	assert_array(refusals).contains_exactly(["Cell: 3 colours, 2 allowed."])
	# Colours the cell already shows, and other cells, are fine.
	_click(session, &"pencil", 1, Vector2i(3, 3))
	_click(session, &"pencil", 2, Vector2i(10, 2))
	assert_int(_index(session, Vector2i(3, 3))).is_equal(1)
	assert_int(_index(session, Vector2i(10, 2))).is_equal(2)
	assert_int(session.clashes.count()).is_equal(0)


func test_a_refused_stroke_leaves_nothing_to_undo() -> void:
	var session: EditorSession = _session()
	_click(session, &"pencil", 1, Vector2i(1, 1))
	var steps: int = session.undo_stack.undo_count()
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_int(session.undo_stack.undo_count()).is_equal(steps)
	session.undo_stack.undo()
	assert_int(_index(session, Vector2i(1, 1))).is_equal(-1)


func test_a_drag_paints_up_to_the_cell_it_would_break() -> void:
	var session: EditorSession = _session()
	_click(session, &"pencil", 1, Vector2i(10, 0))
	session.document.primary_index = 2
	session.tools.select(&"pencil")
	session.press(Vector2i(0, 4), Tool.Ink.PRIMARY)
	session.drag(Vector2i(31, 4))
	session.release(Vector2i(31, 4), Tool.Ink.PRIMARY)
	assert_int(_index(session, Vector2i(5, 4))).is_equal(2)
	assert_int(_index(session, Vector2i(12, 4))).is_equal(-1)
	assert_int(_index(session, Vector2i(20, 4))).is_equal(2)
	assert_int(session.clashes.count()).is_equal(0)


func test_broken_cells_can_be_mended() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	layer.set_pixel(1, 1, 1)
	layer.set_pixel(2, 2, 2)
	layer.mark_changed(Rect2i(0, 0, 8, 8))
	assert_int(session.clashes.count()).is_equal(1)
	# Still broken, but allowed: the cell was broken before.
	_click(session, &"pencil", 3, Vector2i(4, 4))
	assert_int(_index(session, Vector2i(4, 4))).is_equal(3)
	_click(session, &"pencil", 1, Vector2i(4, 4))
	_click(session, &"pencil", 1, Vector2i(2, 2))
	assert_int(session.clashes.count()).is_equal(0)
	# Mended: now strict again.
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_int(_index(session, Vector2i(2, 2))).is_equal(1)


func test_the_fill_skips_pixels_it_would_break() -> void:
	var session: EditorSession = _session()
	_click(session, &"pencil", 1, Vector2i(1, 1))
	_click(session, &"fill", 2, Vector2i(20, 10))
	assert_int(_index(session, Vector2i(20, 10))).is_equal(2)
	assert_int(_index(session, Vector2i(9, 1))).is_equal(2)
	assert_int(_index(session, Vector2i(0, 0))).is_equal(-1)
	assert_int(_index(session, Vector2i(7, 7))).is_equal(-1)
	assert_int(session.clashes.count()).is_equal(0)


func test_erasing_counts_what_shows_through() -> void:
	var session: EditorSession = _session()
	var cell: Array[Rect2i] = [Rect2i(0, 0, 8, 8)]
	assert_str(session.set_selection(SelectionMask.from_runs(session.document.size, cell), "Select")).is_empty()
	assert_str(session.fill_selection(1)).is_empty()
	assert_str(session.deselect()).is_empty()
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_int(_index(session, Vector2i(2, 2))).is_equal(2)
	# Erasing shows background 0: a third colour.
	_click(session, &"eraser", 0, Vector2i(5, 5))
	assert_int(_index(session, Vector2i(5, 5))).is_equal(1)
	# With background 1, erasing shows a colour the cell has.
	session.document.background_index = 1
	_click(session, &"eraser", 0, Vector2i(5, 5))
	assert_int(_index(session, Vector2i(5, 5))).is_equal(-1)


func test_fill_selection_skips_pixels_it_would_break() -> void:
	var session: EditorSession = _session()
	# Two pixels of 1: painting over one alone would still leave 3 colours. (With
	# only one, painting it over swaps colours and frees the rest of the cell.)
	_click(session, &"pencil", 1, Vector2i(1, 1))
	_click(session, &"pencil", 1, Vector2i(2, 2))
	assert_str(session.select_all()).is_empty()
	assert_str(session.fill_selection(2)).is_empty()
	assert_int(_index(session, Vector2i(9, 1))).is_equal(2)
	assert_int(_index(session, Vector2i(3, 3))).is_equal(-1)
	assert_int(_index(session, Vector2i(1, 1))).is_equal(1)
	assert_int(session.clashes.count()).is_equal(0)


func test_pixels_that_do_not_show_are_free() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var bottom: Layer = session.get_active_layer()
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	top.set_pixel(2, 2, 1)
	top.mark_changed(Rect2i(2, 2, 1, 1))
	_click(session, &"pencil", 3, Vector2i(5, 5))
	# Under the top layer's opaque pixel, the bottom one does not show.
	assert_bool(session.set_active_layer(bottom)).is_true()
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_int(_index(session, Vector2i(2, 2))).is_equal(2)
	# Elsewhere it does.
	_click(session, &"pencil", 2, Vector2i(4, 4))
	assert_int(_index(session, Vector2i(4, 4))).is_equal(-1)
	# A hidden layer shows nothing at all.
	bottom.visible = false
	_click(session, &"pencil", 2, Vector2i(4, 4))
	assert_int(_index(session, Vector2i(4, 4))).is_equal(2)


func test_without_a_target_nothing_is_refused() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(16, 16)))
	session.strict = true
	assert_object(session.strict_guard(session.get_active_layer())).is_null()
	_click(session, &"pencil", 9, Vector2i(1, 1))
	assert_int(_index(session, Vector2i(1, 1))).is_equal(9)


# Interface ---------------------------------------------------------------------------

func test_the_menu_item_needs_a_target_and_toggles_strict_mode() -> void:
	var screen: MainScreen = _screen()
	var image: PopupMenu = screen.find_child("Image", true, false) as PopupMenu
	var at: int = image.get_item_index(MainScreen.ImageItem.STRICT)
	assert_str(image.get_item_text(at)).is_equal("Strict Mode")
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_true()
	assert_bool(image.is_item_checked(at)).is_false()
	assert_str(screen.session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	screen.run_image_item(MainScreen.ImageItem.STRICT)
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_false()
	assert_bool(image.is_item_checked(at)).is_true()
	assert_bool(screen.session.strict).is_true()
	screen.run_image_item(MainScreen.ImageItem.STRICT)
	assert_bool(screen.session.strict).is_false()


func test_the_status_bar_says_why_a_write_was_refused() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	session.strict = true
	var bar: StatusBar = screen.find_child("StatusBar", true, false) as StatusBar
	var clash: Label = bar.find_child("Clash", true, false) as Label
	_click(session, &"pencil", 1, Vector2i(1, 1))
	_click(session, &"pencil", 2, Vector2i(2, 2))
	assert_str(clash.text).is_equal("Strict: Cell: 3 colours, 2 allowed.")
	assert_bool(bar.is_showing_refusal()).is_true()
	# Moving the pointer keeps it for a moment.
	bar.show_cursor(Vector2i(3, 3), true)
	assert_str(clash.text).is_equal("Strict: Cell: 3 colours, 2 allowed.")
	(bar.find_child("Refusal", true, false) as Timer).stop()
	bar.show_clash()
	assert_str(clash.text).is_empty()
