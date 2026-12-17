extends GdUnitTestSuite
## M7-04: auto-fix. Image > Fix Clashes makes each broken place right: a cell
## keeps the colours most of its pixels show and the rest take the nearest kept
## colour; the palette limit moves entries past it to the nearest allowed. Each
## changed pixel goes to the layer that shows it. Uses TestTarget
## (tests/support/test_target.gd): mode "cells" allows 2 colours per 8×8 cell
## (black, red, green, white).


func before_test() -> void:
	TargetProfiles.register(TestTarget.new())
	AppSettings.folder = create_temp_dir("autofix")


func after_test() -> void:
	TargetProfiles.unregister(TestTarget.ID)
	AppSettings.folder = "user://"


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	return session


func _fill(layer: Layer, rect: Rect2i, index: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			layer.set_pixel(x, y, index)
	layer.mark_changed(rect)


func _index(layer: Layer, x: int, y: int) -> int:
	return layer.get_index(x, y) if layer.is_opaque(x, y) else -1


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


# Rules -----------------------------------------------------------------------------

func test_a_cell_keeps_its_most_used_colours() -> void:
	var rule: CellColorsRule = CellColorsRule.new(Vector2i(8, 8), 2)
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(256)
	counts[0] = 20
	counts[3] = 30
	counts[5] = 10
	counts[7] = 4
	assert_array(Array(rule.kept_colors(counts, 0))).contains_exactly([3, 0])
	# Ties keep the lower index.
	counts[5] = 20
	assert_array(Array(rule.kept_colors(counts, 0))).contains_exactly([3, 0])
	# A free background is kept on top of the allowed colours.
	var multi: CellColorsRule = CellColorsRule.new(Vector2i(4, 8), 2, true)
	assert_array(Array(multi.kept_colors(counts, 0))).contains_exactly([3, 5, 0])


func test_other_colours_take_the_nearest_kept_one() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE, Color(0.15, 0.15, 0.15), Color(0.9, 0.9, 0.9)])
	var kept: PackedByteArray = PackedByteArray([0, 1])
	assert_int(TargetRule.nearest_allowed(2, kept, colors)).is_equal(0)
	assert_int(TargetRule.nearest_allowed(3, kept, colors)).is_equal(1)
	var picture: Image = Image.create_empty(16, 8, false, IndexImage.FORMAT)
	for x: int in 8:
		picture.set_pixel(x, 0, IndexImage.encode(1, IndexImage.OPAQUE))
	picture.set_pixel(3, 3, IndexImage.encode(2, IndexImage.OPAQUE))
	picture.set_pixel(4, 4, IndexImage.encode(3, IndexImage.OPAQUE))
	picture.set_pixel(12, 4, IndexImage.encode(3, IndexImage.OPAQUE))
	var rule: CellColorsRule = CellColorsRule.new(Vector2i(8, 8), 2)
	var whole: Rect2i = Rect2i(0, 0, 16, 8)
	assert_int(rule.fix(picture, colors, 0, whole)).is_equal(1)
	assert_int(IndexImage.get_index(picture, 3, 3)).is_equal(0)
	assert_int(IndexImage.get_index(picture, 4, 4)).is_equal(1)
	# The other cell was right: left alone.
	assert_int(IndexImage.get_index(picture, 12, 4)).is_equal(3)
	assert_array(rule.check(picture, 0, whole)).is_empty()
	assert_int(rule.fix(picture, colors, 0, whole)).is_equal(0)


func test_entries_past_the_limit_take_the_nearest_allowed() -> void:
	var colors: PackedColorArray = Palette.grayscale(16).get_colors()
	var picture: Image = Image.create_empty(8, 2, false, IndexImage.FORMAT)
	picture.set_pixel(1, 0, IndexImage.encode(15, IndexImage.OPAQUE))
	picture.set_pixel(2, 1, IndexImage.encode(3, IndexImage.OPAQUE))
	var rule: IndexLimitRule = IndexLimitRule.new(8)
	assert_int(rule.fix(picture, colors, 0, Rect2i(0, 0, 8, 2))).is_equal(1)
	assert_int(IndexImage.get_index(picture, 1, 0)).is_equal(7)
	assert_int(IndexImage.get_index(picture, 2, 1)).is_equal(3)
	# Clear pixels showing a background past the limit are painted.
	var clear: Image = Image.create_empty(4, 1, false, IndexImage.FORMAT)
	assert_int(rule.fix(clear, colors, 12, Rect2i(0, 0, 4, 1))).is_equal(1)
	assert_int(IndexImage.get_index(clear, 0, 0)).is_equal(7)
	assert_int(IndexImage.get_coverage(clear, 0, 0)).is_equal(IndexImage.OPAQUE)


# Session ----------------------------------------------------------------------------

func test_fix_clashes_makes_the_picture_right_in_one_undo_step() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_fill(layer, Rect2i(0, 0, 8, 4), 1)
	_fill(layer, Rect2i(2, 6, 1, 1), 2)
	_fill(layer, Rect2i(9, 1, 1, 1), 1)
	assert_int(session.clashes.count()).is_equal(1)
	var steps: int = session.undo_stack.undo_count()
	assert_str(session.fix_clashes()).is_empty()
	assert_int(session.clashes.count()).is_equal(0)
	assert_int(_index(layer, 2, 6)).is_not_equal(2)
	assert_int(_index(layer, 0, 0)).is_equal(1)
	assert_int(_index(layer, 9, 1)).is_equal(1)
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 1)
	assert_str(session.undo_stack.undo_label()).is_equal("Fix Clashes")
	session.undo_stack.undo()
	assert_int(_index(layer, 2, 6)).is_equal(2)
	assert_int(session.clashes.count()).is_equal(1)


func test_nothing_to_fix_says_so() -> void:
	var session: EditorSession = _session()
	assert_str(session.fix_clashes()).is_equal("Nothing to fix: no clashes.")
	var plain: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(plain.fix_clashes()).is_equal("The document has no target PixelForge knows.")


func test_pixels_are_fixed_on_the_layer_that_shows_them() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var bottom: Layer = session.get_active_layer()
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	# Cell 0: 40 pixels of red below, 20 of green above, 4 showing the background.
	_fill(bottom, Rect2i(0, 0, 8, 5), 1)
	_fill(top, Rect2i(0, 5, 8, 2), 2)
	_fill(top, Rect2i(0, 7, 4, 1), 2)
	# Under green: red that does not show stays.
	_fill(bottom, Rect2i(0, 6, 1, 1), 1)
	assert_bool(session.set_active_layer(bottom)).is_true()
	assert_str(session.fix_clashes()).is_empty()
	assert_int(session.clashes.count()).is_equal(0)
	# The background pixels are painted on the active layer.
	var black_to: int = TargetRule.nearest_allowed(0, PackedByteArray([1, 2]), document.get_palette().get_colors())
	for x: int in range(4, 8):
		assert_int(_index(bottom, x, 7)).is_equal(black_to)
		assert_int(_index(top, x, 7)).is_equal(-1)
	assert_int(_index(top, 0, 5)).is_equal(2)
	assert_int(_index(bottom, 0, 6)).is_equal(1)


func test_layers_that_cannot_be_painted_are_left() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var bottom: Layer = session.get_active_layer()
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	_fill(bottom, Rect2i(0, 0, 8, 4), 1)
	_fill(top, Rect2i(3, 6, 1, 1), 2)
	top.locked = true
	var steps: int = session.undo_stack.undo_count()
	assert_str(session.fix_clashes()).starts_with("1 clash could not be fixed")
	assert_int(_index(top, 3, 6)).is_equal(2)
	assert_int(session.undo_stack.undo_count()).is_equal(steps)


func test_hidden_layers_are_not_touched() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var bottom: Layer = session.get_active_layer()
	var hidden: Layer = document.new_layer("Hidden")
	document.add_layer(hidden)
	_fill(hidden, Rect2i(0, 0, 8, 8), 3)
	hidden.visible = false
	_fill(bottom, Rect2i(0, 0, 8, 4), 1)
	_fill(bottom, Rect2i(5, 5, 1, 1), 2)
	assert_str(session.fix_clashes()).is_empty()
	assert_int(_index(hidden, 5, 5)).is_equal(3)
	assert_int(_index(bottom, 5, 5)).is_not_equal(2)


func test_a_selection_fixes_only_the_places_it_touches() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	for cell: int in [0, 2]:
		_fill(layer, Rect2i(cell * 8, 0, 8, 4), 1)
		_fill(layer, Rect2i(cell * 8 + 2, 6, 1, 1), 2)
	assert_int(session.clashes.count()).is_equal(2)
	var runs: Array[Rect2i] = [Rect2i(17, 1, 2, 2)]
	assert_str(session.set_selection(SelectionMask.from_runs(session.document.size, runs), "Select")).is_empty()
	assert_str(session.fix_clashes()).is_empty()
	assert_int(_index(layer, 2, 6)).is_equal(2)
	assert_int(_index(layer, 18, 6)).is_not_equal(2)
	assert_int(session.clashes.count()).is_equal(1)


# Interface ---------------------------------------------------------------------------

func test_the_menu_item_needs_clashes() -> void:
	var screen: MainScreen = _screen()
	var image: PopupMenu = screen.find_child("Image", true, false) as PopupMenu
	var at: int = image.get_item_index(MainScreen.ImageItem.FIX_CLASHES)
	assert_str(image.get_item_text(at)).is_equal("Fix Clashes")
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_true()
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_true()
	var layer: Layer = session.get_active_layer()
	_fill(layer, Rect2i(0, 0, 8, 4), 1)
	_fill(layer, Rect2i(2, 6, 1, 1), 2)
	image.about_to_popup.emit()
	assert_bool(image.is_item_disabled(at)).is_false()
	screen.run_image_item(MainScreen.ImageItem.FIX_CLASHES)
	assert_int(session.clashes.count()).is_equal(0)
