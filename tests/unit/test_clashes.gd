extends GdUnitTestSuite
## M7-02: the clash overlay. ClashTracker keeps the places breaking the target up
## to date as pixels change; the canvas outlines them, View > Clash Overlay turns
## it off, and the status bar says what is wrong under the pointer.
## Uses TestTarget (tests/support/test_target.gd).


func before_test() -> void:
	TargetProfiles.register(TestTarget.new())
	AppSettings.folder = create_temp_dir("clashes")


func after_test() -> void:
	TargetProfiles.unregister(TestTarget.ID)
	AppSettings.folder = "user://"


func _session(mode: StringName = &"cells", screen: StringName = &"screen") -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(TestTarget.ID, mode, screen)).is_empty()
	return session


## The pixels the clashes cover, for comparing results however they are split.
func _covered(clashes: Array[TargetClash]) -> Dictionary[Vector2i, bool]:
	var covered: Dictionary[Vector2i, bool] = {}
	for clash: TargetClash in clashes:
		for y: int in range(clash.rect.position.y, clash.rect.end.y):
			for x: int in range(clash.rect.position.x, clash.rect.end.x):
				covered[Vector2i(x, y)] = true
	return covered


## Writes a pixel and tells the document, as tools do after each segment.
func _paint(layer: Layer, x: int, y: int, index: int) -> void:
	layer.set_pixel(x, y, index)
	layer.mark_changed(Rect2i(x, y, 1, 1))


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


# Tracker ---------------------------------------------------------------------------

func test_a_document_without_a_target_has_no_clashes() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(32, 16)))
	session.document.get_layer(0).set_pixel(1, 1, 7)
	session.clashes.flush()
	assert_bool(session.clashes.has_target()).is_false()
	assert_int(session.clashes.count()).is_equal(0)


func test_painting_updates_the_clashes() -> void:
	var session: EditorSession = _session()
	assert_bool(session.clashes.has_target()).is_true()
	assert_int(session.clashes.count()).is_equal(0)
	var layer: Layer = session.document.get_layer(0)
	_paint(layer, 9, 1, 1)
	_paint(layer, 10, 2, 2)
	assert_array(session.clashes.rects()).contains_exactly([Rect2i(8, 0, 8, 8)])
	assert_str(session.clashes.clash_at(Vector2i(15, 7)).message).contains("3 colours")
	assert_object(session.clashes.clash_at(Vector2i(3, 3))).is_null()
	# Painting the third colour over makes the cell right again.
	_paint(layer, 10, 2, 1)
	assert_int(session.clashes.count()).is_equal(0)


func test_changes_are_checked_once_per_frame() -> void:
	var session: EditorSession = _session()
	var signals: Array[int] = [0]
	session.clashes.changed.connect(func() -> void: signals[0] += 1)
	var layer: Layer = session.document.get_layer(0)
	for x: int in 6:
		_paint(layer, x, 0, 1 + x % 2)
	assert_int(signals[0]).is_equal(0)
	await get_tree().process_frame
	assert_int(signals[0]).is_equal(1)
	assert_int(session.clashes.count()).is_equal(1)


func test_strokes_and_undo_update_the_clashes() -> void:
	var session: EditorSession = _session()
	session.document.primary_index = 1
	session.tools.select(&"pencil")
	session.press(Vector2i(2, 2), Tool.Ink.PRIMARY)
	session.release(Vector2i(2, 2), Tool.Ink.PRIMARY)
	session.document.primary_index = 2
	session.press(Vector2i(4, 4), Tool.Ink.PRIMARY)
	session.release(Vector2i(4, 4), Tool.Ink.PRIMARY)
	assert_array(session.clashes.rects()).contains_exactly([Rect2i(0, 0, 8, 8)])
	session.undo_stack.undo()
	assert_int(session.clashes.count()).is_equal(0)
	session.undo_stack.redo()
	assert_int(session.clashes.count()).is_equal(1)


func test_incremental_checks_match_a_full_check() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 702
	for mode: StringName in [&"cells", &"planes"]:
		var session: EditorSession = _session(mode, &"screen" if mode == &"cells" else &"pal")
		var document: Document = session.document
		var target_mode: TargetMode = TestTarget.new().get_mode(mode)
		var layer: Layer = document.get_layer(0)
		for step: int in 150:
			var at: Vector2i = Vector2i(random.randi_range(0, document.size.x - 1), random.randi_range(0, document.size.y - 1))
			var index: int = random.randi_range(0, 11)
			if random.randf() < 0.3:
				# A small block, as a brush paints.
				for y: int in range(at.y, mini(at.y + 3, document.size.y)):
					for x: int in range(at.x, mini(at.x + 3, document.size.x)):
						_paint(layer, x, y, index)
			else:
				_paint(layer, at.x, at.y, index)
			var expected: Dictionary[Vector2i, bool] = _covered(TargetCheck.clashes(document, target_mode))
			var tracked: Dictionary[Vector2i, bool] = _covered(session.clashes.clashes())
			assert_int(tracked.size()).override_failure_message("%s step %d" % [mode, step]) \
				.is_equal(expected.size())
			for pixel: Vector2i in expected:
				assert_bool(tracked.has(pixel)).override_failure_message("%s step %d misses %s" \
					% [mode, step, pixel]).is_true()


func test_hidden_layers_and_the_background_count_as_exported() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	top.visible = false
	_paint(top, 1, 1, 1)
	_paint(top, 2, 2, 2)
	assert_int(session.clashes.count()).is_equal(0)
	top.visible = true
	assert_int(session.clashes.count()).is_equal(1)
	# With background 1, clear pixels show 1: the cell holds 1 and 2 only.
	document.background_index = 1
	assert_int(session.clashes.count()).is_equal(0)


func test_setting_and_clearing_the_target_updates_the_clashes() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(32, 16)))
	var layer: Layer = session.document.get_layer(0)
	_paint(layer, 1, 1, 1)
	_paint(layer, 2, 2, 2)
	assert_bool(session.clashes.has_target()).is_false()
	assert_str(session.set_target(TestTarget.ID, &"cells", &"screen")).is_empty()
	assert_bool(session.clashes.has_target()).is_true()
	assert_int(session.clashes.count()).is_equal(1)
	session.clear_target()
	assert_bool(session.clashes.has_target()).is_false()
	assert_int(session.clashes.count()).is_equal(0)


# Overlay, menu and status bar ------------------------------------------------------

func test_the_canvas_outlines_the_clashes() -> void:
	var screen: MainScreen = _screen()
	assert_str(screen.session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	var layer: Layer = screen.session.document.get_layer(0)
	_paint(layer, 17, 9, 1)
	_paint(layer, 18, 9, 2)
	screen.session.clashes.flush()
	var overlay: ClashOverlay = screen.canvas_area.clash_overlay
	assert_array(overlay.get_rects()).contains_exactly([Rect2i(16, 8, 8, 8)])
	assert_that(overlay.document_size).is_equal(Vector2i(32, 16))
	# View > Clash Overlay hides them, and shows them again.
	screen.run_view_item(MainScreen.ViewItem.CLASHES)
	assert_array(overlay.get_rects()).is_empty()
	screen.run_view_item(MainScreen.ViewItem.CLASHES)
	assert_int(overlay.get_rects().size()).is_equal(1)


func test_the_menu_item_needs_a_target() -> void:
	var screen: MainScreen = _screen()
	var view: PopupMenu = screen.find_child("View", true, false) as PopupMenu
	var at: int = view.get_item_index(MainScreen.ViewItem.CLASHES)
	assert_str(view.get_item_text(at)).is_equal("Clash Overlay")
	assert_bool(view.is_item_disabled(at)).is_true()
	assert_bool(view.is_item_checked(at)).is_true()
	assert_str(screen.session.new_target_document(TestTarget.ID, &"planes", &"pal")).is_empty()
	assert_bool(view.is_item_disabled(at)).is_false()
	assert_array(screen.canvas_area.clash_overlay.get_rects()).is_empty()


func test_the_status_bar_says_what_is_wrong_under_the_pointer() -> void:
	var screen: MainScreen = _screen()
	assert_str(screen.session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	var layer: Layer = screen.session.document.get_layer(0)
	for cell: int in [0, 2]:
		_paint(layer, cell * 8 + 1, 1, 1)
		_paint(layer, cell * 8 + 2, 2, 2)
	screen.session.clashes.flush()
	var bar: StatusBar = screen.find_child("StatusBar", true, false) as StatusBar
	var clash: Label = bar.find_child("Clash", true, false) as Label
	bar.show_cursor(Vector2i(20, 3), true)
	assert_str(clash.text).is_equal("Cell: 3 colours, 2 allowed.")
	assert_str(clash.tooltip_text).is_equal(clash.text)
	bar.show_cursor(Vector2i(12, 3), true)
	assert_str(clash.text).is_equal("2 clashes")
	bar.show_cursor(Vector2i(-1, -1), false)
	assert_str(clash.text).is_equal("2 clashes")
	_paint(layer, 2, 2, 1)
	_paint(layer, 18, 2, 1)
	screen.session.clashes.flush()
	assert_str(clash.text).is_empty()


func test_the_overlay_draws_inside_the_document_rectangle() -> void:
	var overlay: ClashOverlay = auto_free(ClashOverlay.new())
	add_child(overlay)
	overlay.document_size = Vector2i(16, 16)
	overlay.size = Vector2(64.0, 64.0)
	overlay.show_rects([Rect2i(4, 4, 4, 8)] as Array[Rect2i])
	await get_tree().process_frame
	assert_array(overlay.get_rects()).contains_exactly([Rect2i(4, 4, 4, 8)])
	overlay.show_rects([] as Array[Rect2i])
	assert_array(overlay.get_rects()).is_empty()
