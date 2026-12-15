extends GdUnitTestSuite
## The M3 editor UI: range edits through the session and their undo, the range
## editor panel, the brackets on the palette strip, the Tab switch, the playback
## bar, and drawing while cycling (M3-11..15).


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	screen.session.new_document(Vector2i(16, 8), null, BuiltinPalettes.make(&"db32"))
	return screen


func _session() -> EditorSession:
	return EditorSession.new(Document.create(Vector2i(16, 8), BuiltinPalettes.make(&"db32")))


func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	return event


func _click(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	return event


# Session ------------------------------------------------------------------------

func test_add_range_spans_primary_to_secondary() -> void:
	var session: EditorSession = _session()
	session.document.primary_index = 9
	session.document.secondary_index = 4
	assert_str(session.add_range()).is_empty()
	var cycle: CycleRange = session.edited_ranges().get_range(0)
	assert_int(cycle.start_index).is_equal(4)
	assert_int(cycle.end_index).is_equal(9)
	# The same index for both: a short range starting there.
	session.document.secondary_index = 9
	session.add_range()
	assert_int(session.edited_ranges().get_range(1).start_index).is_equal(9)
	assert_int(session.edited_ranges().get_range(1).end_index).is_equal(12)
	while not session.edited_ranges().is_full():
		session.add_range()
	assert_str(session.add_range()).is_equal(EditorSession.PROBLEM_RANGES_FULL)


func test_range_edits_are_undo_steps() -> void:
	var session: EditorSession = _session()
	var ranges: CycleRangeSet = session.edited_ranges()
	session.add_range()
	session.add_range()
	var edited: CycleRange = CycleRange.create(3, 7, 2.5, CycleRange.Direction.PING_PONG, CycleRange.Mode.SMOOTH)
	edited.active = false
	assert_str(session.set_range(0, edited)).is_empty()
	assert_bool(ranges.get_range(0).equals(edited)).is_true()
	session.move_range(0, 1)
	assert_bool(ranges.get_range(1).equals(edited)).is_true()
	session.remove_range(1)
	assert_int(ranges.count()).is_equal(1)
	assert_int(session.undo_stack.undo_count()).is_equal(5)
	session.undo()
	session.undo()
	session.undo()
	assert_bool(ranges.get_range(0).active).is_true()
	session.undo()
	session.undo()
	assert_int(ranges.count()).is_equal(0)
	assert_str(session.remove_range(0)).is_not_empty()


func test_dragging_bracket_ends_is_one_undo_step() -> void:
	var session: EditorSession = _session()
	session.add_range()
	var cycle: CycleRange = session.edited_ranges().get_range(0)
	var before: Vector2i = Vector2i(cycle.start_index, cycle.end_index)
	for end: int in [5, 8, 12]:
		session.preview_range_bounds(0, before.x, end)
	assert_int(session.edited_ranges().get_range(0).end_index).is_equal(12)
	session.commit_range_edit()
	assert_int(session.undo_stack.undo_count()).is_equal(2)
	session.undo()
	var back: CycleRange = session.edited_ranges().get_range(0)
	assert_that(Vector2i(back.start_index, back.end_index)).is_equal(before)


func test_edits_go_to_the_set_the_layer_uses() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	assert_object(session.edited_ranges()).is_same(layer.cycle_ranges)
	assert_str(session.set_layer_uses_document_ranges(true)).is_empty()
	assert_bool(session.edits_document_ranges()).is_true()
	session.add_range()
	assert_int(session.document.cycle_ranges.count()).is_equal(1)
	assert_int(layer.cycle_ranges.count()).is_equal(0)


func test_assign_copies_a_set_in_one_change() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	ranges.add(CycleRange.create(0, 3))
	var other: CycleRangeSet = CycleRangeSet.new()
	other.add(CycleRange.create(4, 9))
	other.add(CycleRange.create(10, 12))
	var changes: Array[int] = [0]
	ranges.changed.connect(func() -> void: changes[0] += 1)
	ranges.assign(other)
	assert_int(changes[0]).is_equal(1)
	assert_bool(ranges.equals(other)).is_true()
	# Copies: editing the source leaves the set alone, editing the set signals.
	other.get_range(0).speed = 1.0
	assert_bool(ranges.equals(other)).is_false()
	ranges.get_range(0).speed = 1.0
	assert_int(changes[0]).is_equal(2)


# The range editor panel ---------------------------------------------------------

func test_panel_shows_and_edits_the_ranges() -> void:
	var screen: MainScreen = _screen()
	var panel: CycleRangePanel = screen.cycle_range_panel
	var session: EditorSession = screen.session
	session.document.primary_index = 2
	session.document.secondary_index = 9
	(panel.find_child("Add", true, false) as Button).pressed.emit()
	session.document.primary_index = 5
	session.document.secondary_index = 12
	session.add_range()
	assert_int(panel.row_count()).is_equal(2)
	# The second range overlaps the first, which wins: it is flagged.
	assert_bool(panel.get_control(1, "Overlap").visible).is_true()
	assert_bool(panel.get_control(0, "Overlap").visible).is_false()
	var end: SpinBox = panel.get_control(0, "End") as SpinBox
	end.value = 4
	assert_int(session.edited_ranges().get_range(0).end_index).is_equal(4)
	assert_bool(panel.get_control(1, "Overlap").visible).is_false()
	var direction: OptionButton = panel.get_control(1, "Direction") as OptionButton
	direction.select(2)
	direction.item_selected.emit(2)
	assert_int(session.edited_ranges().get_range(1).direction).is_equal(CycleRange.Direction.PING_PONG)
	(panel.get_control(0, "Delete") as Button).pressed.emit()
	assert_int(panel.row_count()).is_equal(1)
	session.undo()
	assert_int(panel.row_count()).is_equal(2)


func test_panel_switches_between_own_and_document_ranges() -> void:
	var screen: MainScreen = _screen()
	var panel: CycleRangePanel = screen.cycle_range_panel
	var session: EditorSession = screen.session
	session.add_range()
	assert_int(panel.row_count()).is_equal(1)
	(panel.find_child("UseDocument", true, false) as CheckBox).toggled.emit(true)
	assert_bool(session.get_active_layer().use_document_ranges).is_true()
	assert_int(panel.row_count()).is_equal(0)
	assert_str((panel.find_child("Source", true, false) as Label).text).contains("Document set")
	# Reference layers hold no indices: nothing to add.
	session.document.add_layer(session.document.new_layer("Ref", Layer.Kind.REFERENCE))
	session.set_active_layer(session.document.get_layer(1))
	assert_bool((panel.find_child("Add", true, false) as Button).disabled).is_true()


# Brackets on the palette strip ---------------------------------------------------

func test_bracket_handles_sit_on_the_range_ends() -> void:
	var swatches: PaletteStrip.Swatches = auto_free(PaletteStrip.Swatches.new())
	add_child(swatches)
	swatches.palette = BuiltinPalettes.make(&"db32")
	swatches.size = Vector2(32 * 16, 16)
	swatches.fit()
	swatches.ranges = [CycleRange.create(2, 5), CycleRange.create(9, 9)]
	assert_that(swatches.handle_at(Vector2(2 * 16 + 4, 2))).is_equal(Vector2i(0, PaletteStrip.Swatches.START))
	assert_that(swatches.handle_at(Vector2(5 * 16 + 4, 2))).is_equal(Vector2i(0, PaletteStrip.Swatches.END))
	# Lower in the swatch it is an ordinary pick; inside the range there is no handle.
	assert_that(swatches.handle_at(Vector2(2 * 16 + 4, 12))).is_equal(PaletteStrip.Swatches.NO_HANDLE)
	assert_that(swatches.handle_at(Vector2(3 * 16 + 4, 2))).is_equal(PaletteStrip.Swatches.NO_HANDLE)
	# One-entry range: left half is the start, right half the end.
	assert_that(swatches.handle_at(Vector2(9 * 16 + 2, 2))).is_equal(Vector2i(1, PaletteStrip.Swatches.START))
	assert_that(swatches.handle_at(Vector2(9 * 16 + 12, 2))).is_equal(Vector2i(1, PaletteStrip.Swatches.END))


func test_dragging_a_bracket_does_not_pick_a_colour() -> void:
	var swatches: PaletteStrip.Swatches = auto_free(PaletteStrip.Swatches.new())
	add_child(swatches)
	swatches.palette = BuiltinPalettes.make(&"db32")
	swatches.size = Vector2(32 * 16, 16)
	swatches.fit()
	swatches.ranges = [CycleRange.create(2, 5)]
	var picks: Array[int] = []
	var drags: Array[Vector3i] = []
	var releases: Array[int] = [0]
	swatches.picked.connect(func(index: int, _button: MouseButton) -> void: picks.append(index))
	swatches.bracket_dragged.connect(func(at: int, side: int, index: int) -> void:
		drags.append(Vector3i(at, side, index)))
	swatches.bracket_released.connect(func() -> void: releases[0] += 1)
	swatches._gui_input(_click(Vector2(5 * 16 + 4, 2), true))
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(8 * 16 + 4, 10)
	swatches._gui_input(motion)
	swatches._gui_input(_click(Vector2(8 * 16 + 4, 10), false))
	assert_array(picks).is_empty()
	assert_array(drags).is_equal([Vector3i(0, PaletteStrip.Swatches.END, 8)])
	assert_int(releases[0]).is_equal(1)
	swatches._gui_input(_click(Vector2(3 * 16 + 4, 10), true))
	assert_array(picks).is_equal([3])


func test_strip_brackets_follow_and_edit_the_ranges() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	session.document.primary_index = 2
	session.document.secondary_index = 6
	session.add_range()
	var strip: PaletteStrip = screen.palette_strip
	assert_int(strip.swatches.ranges.size()).is_equal(1)
	strip.drag_bracket(0, PaletteStrip.Swatches.START, 4)
	strip.drag_bracket(0, PaletteStrip.Swatches.START, 9)
	var cycle: CycleRange = session.edited_ranges().get_range(0)
	# Dragging the start past the end takes the end along.
	assert_that(Vector2i(cycle.start_index, cycle.end_index)).is_equal(Vector2i(9, 9))
	session.commit_range_edit()
	session.undo()
	cycle = session.edited_ranges().get_range(0)
	assert_that(Vector2i(cycle.start_index, cycle.end_index)).is_equal(Vector2i(2, 6))
	assert_int(strip.swatches.ranges[0].start_index).is_equal(2)


# Tab and the playback bar ----------------------------------------------------------

func test_tab_toggles_cycling_for_the_whole_document() -> void:
	var screen: MainScreen = _screen()
	assert_str(String(Shortcuts.action_for(_key(KEY_TAB)))).is_equal(String(Shortcuts.TOGGLE_CYCLING))
	assert_bool(screen.clock.enabled).is_true()
	assert_bool(screen.handle_key(_key(KEY_TAB))).is_true()
	assert_bool(screen.clock.enabled).is_false()
	assert_bool(screen.playback_bar.get_button("Cycling").button_pressed).is_false()
	screen.handle_key(_key(KEY_TAB))
	assert_bool(screen.clock.enabled).is_true()


func test_playback_bar_plays_steps_and_scrubs() -> void:
	var screen: MainScreen = _screen()
	var bar: PlaybackBar = screen.playback_bar
	var clock: CycleClock = screen.clock
	assert_float(bar.get_loop_seconds()).is_equal(0.0)
	assert_str(bar.get_time_text()).contains("no loop")
	screen.session.document.primary_index = 2
	screen.session.document.secondary_index = 9
	screen.session.add_range()
	# Eight entries at 10 steps per second: 0.8 s.
	assert_float(bar.get_loop_seconds()).is_equal_approx(0.8, 0.0001)
	bar.get_button("Play").pressed.emit()
	assert_bool(clock.playing).is_true()
	bar.get_button("Play").pressed.emit()
	assert_bool(clock.playing).is_false()
	bar.get_button("StepForward").pressed.emit()
	assert_int(clock.frame).is_equal(1)
	bar.get_button("StepBack").pressed.emit()
	assert_int(clock.frame).is_equal(0)
	bar.scrub(1.0)
	assert_float(clock.time).is_equal(1.0)
	assert_str(bar.get_time_text()).is_equal("0.20 / 0.80 s")
	bar.get_button("Rewind").pressed.emit()
	assert_float(clock.time).is_equal(0.0)
	bar.get_button("Cycling").toggled.emit(false)
	assert_bool(clock.enabled).is_false()
	# Hidden layers do not count towards the loop.
	screen.session.get_active_layer().visible = false
	assert_float(bar.get_loop_seconds()).is_equal(0.0)


# Drawing while cycling (M3-15) ----------------------------------------------------

func test_tools_write_and_pick_raw_indices_while_cycling() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	var document: Document = session.document
	document.primary_index = 2
	document.secondary_index = 9
	session.add_range()
	screen.clock.time = 0.35
	var ranges: Array[CycleRange] = CycleMath.effective_ranges(document, session.get_active_layer())
	# On screen index 2 shows another slot now ...
	assert_int(CycleMath.shown_index(2, CycleMath.uniforms_at(ranges, 0.35))).is_not_equal(2)
	# ... but the pencil writes 2 and the eyedropper picks 2.
	session.tools.select(&"pencil")
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.release(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_int(session.get_active_layer().get_index(1, 1)).is_equal(2)
	document.primary_index = 0
	session.tools.select(&"eyedropper")
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.release(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_int(document.primary_index).is_equal(2)
