extends GdUnitTestSuite
## Palette edits through the session, their undo, and the palette editor.

const COLORS: Array[Color] = [Color.BLACK, Color.RED, Color.GREEN, Color.BLUE, Color.WHITE, Color.RED]


## A document whose palette is COLORS, with pixels 1, 2, 3 in the first row of
## the bottom layer and 4 in a second layer.
func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(8, 8), Palette.new(PackedColorArray(COLORS)))
	var bottom: Layer = document.get_layer(0)
	for x: int in 3:
		bottom.set_pixel(x, 0, x + 1)
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	top.set_pixel(7, 7, 4)
	document.primary_index = 1
	document.secondary_index = 3
	return EditorSession.new(document)


func _palette(session: EditorSession) -> Palette:
	return session.document.get_palette()


## What the picture shows: the colour of every opaque pixel, top layer winning.
func _looks(session: EditorSession) -> Array[Color]:
	var shown: Array[Color] = []
	var document: Document = session.document
	for y: int in document.size.y:
		for x: int in document.size.x:
			var index: int = EyedropperTool.index_at(document, Vector2i(x, y))
			shown.append(Color.TRANSPARENT if index < 0 else _palette(session).get_color(index))
	return shown


func _indices(session: EditorSession) -> Array[int]:
	var bottom: Layer = session.document.get_layer(0)
	return [bottom.get_index(0, 0), bottom.get_index(1, 0), bottom.get_index(2, 0)]


# Colours ------------------------------------------------------------------------

func test_set_colour_snaps_and_undoes() -> void:
	var session: EditorSession = _session()
	_palette(session).bit_depth = 4
	assert_str(session.set_palette_color(2, Color8(100, 150, 200))).is_empty()
	assert_that(_palette(session).get_color(2)).is_equal(Color8(102, 153, 204))
	session.undo()
	assert_that(_palette(session).get_color(2)).is_equal(Color.GREEN)


func test_live_edits_become_one_undo_step() -> void:
	var session: EditorSession = _session()
	session.preview_palette_color(1, Color.ORANGE)
	session.preview_palette_color(1, Color.PURPLE)
	assert_that(_palette(session).get_color(1)).is_equal(Color.PURPLE)
	assert_int(session.undo_stack.undo_count()).is_equal(0)
	# Undo first turns the live edits into their step, then undoes it.
	assert_bool(session.undo()).is_true()
	assert_that(_palette(session).get_color(1)).is_equal(Color.RED)
	assert_bool(session.redo()).is_true()
	assert_that(_palette(session).get_color(1)).is_equal(Color.PURPLE)
	session.preview_palette_color(2, Color.GREEN)
	session.commit_palette_edit()
	assert_int(session.undo_stack.undo_count()).is_equal(1)


func test_locked_palettes_refuse_colour_changes() -> void:
	var session: EditorSession = _session()
	session.set_palette_color(1, Color.ORANGE)
	session.set_palette_locked(true)
	assert_str(session.set_palette_color(1, Color.PURPLE)).is_equal(EditorSession.PROBLEM_LOCKED)
	assert_str(session.move_palette_entry(1, 2, true)).is_equal(EditorSession.PROBLEM_LOCKED)
	assert_str(session.sort_palette(0, 5, PaletteOps.SortKey.HUE)).is_equal(EditorSession.PROBLEM_LOCKED)
	assert_str(session.spread_palette_gradient(0, 5, true)).is_equal(EditorSession.PROBLEM_LOCKED)
	assert_str(session.resize_palette(16)).is_equal(EditorSession.PROBLEM_LOCKED)
	assert_str(session.set_palette_bit_depth(4, true)).is_equal(EditorSession.PROBLEM_LOCKED)
	# Undo still works on a locked palette, and leaves it locked.
	assert_bool(session.undo()).is_true()
	assert_that(_palette(session).get_color(1)).is_equal(Color.RED)
	assert_bool(_palette(session).locked).is_true()


# Moving and swapping ------------------------------------------------------------

func test_move_with_remap_keeps_the_picture() -> void:
	var session: EditorSession = _session()
	var before: Array[Color] = _looks(session)
	assert_str(session.move_palette_entry(1, 4, true)).is_empty()
	assert_array(_looks(session)).is_equal(before)
	assert_array(_indices(session)).is_equal([4, 1, 2])
	assert_int(session.document.get_layer(1).get_index(7, 7)).is_equal(3)
	# The primary index follows its colour too.
	assert_int(session.document.primary_index).is_equal(4)
	assert_int(session.undo_stack.undo_count()).is_equal(1)
	session.undo()
	assert_array(_indices(session)).is_equal([1, 2, 3])
	assert_int(session.document.primary_index).is_equal(1)


func test_move_without_remap_keeps_the_indices() -> void:
	var session: EditorSession = _session()
	session.move_palette_entry(1, 4, false)
	assert_array(_indices(session)).is_equal([1, 2, 3])
	assert_that(_palette(session).get_color(1)).is_equal(Color.GREEN)
	assert_that(_palette(session).get_color(4)).is_equal(Color.RED)
	assert_int(session.document.primary_index).is_equal(1)


func test_swap() -> void:
	var session: EditorSession = _session()
	var before: Array[Color] = _looks(session)
	session.swap_palette_entries(1, 3, true)
	assert_array(_looks(session)).is_equal(before)
	assert_array(_indices(session)).is_equal([3, 2, 1])
	session.swap_palette_entries(1, 3, false)
	assert_array(_indices(session)).is_equal([3, 2, 1])
	assert_that(_palette(session).get_color(1)).is_equal(Color.RED)


func test_sort_keeps_the_picture() -> void:
	var session: EditorSession = _session()
	var before: Array[Color] = _looks(session)
	assert_str(session.sort_palette(0, 5, PaletteOps.SortKey.LUMINANCE)).is_empty()
	assert_array(_looks(session)).is_equal(before)
	assert_that(_palette(session).get_color(0)).is_equal(Color.BLACK)
	assert_that(_palette(session).get_color(5)).is_equal(Color.WHITE)


# Gradient, duplicates, unused ---------------------------------------------------

func test_gradient_spread_is_undoable() -> void:
	var session: EditorSession = _session()
	assert_str(session.spread_palette_gradient(0, 4, false)).is_empty()
	assert_float(_palette(session).get_color(2).g).is_equal_approx(0.5, 0.01)
	assert_str(session.spread_palette_gradient(0, 1, false)).is_not_empty()
	session.undo()
	assert_that(_palette(session).get_color(2)).is_equal(Color.GREEN)


func test_merge_duplicates_and_find_unused() -> void:
	var session: EditorSession = _session()
	session.document.get_layer(0).set_pixel(5, 5, 5)
	assert_array(Array(session.unused_palette_entries())).is_equal([0])
	assert_str(session.merge_duplicate_colors()).is_empty()
	assert_int(session.document.get_layer(0).get_index(5, 5)).is_equal(1)
	assert_array(Array(session.unused_palette_entries())).is_equal([0, 5])
	assert_int(_palette(session).size()).is_equal(6)
	assert_str(session.merge_duplicate_colors()).is_empty()
	session.undo()
	assert_int(session.document.get_layer(0).get_index(5, 5)).is_equal(5)
	# Merging only moves pixels, so a locked palette allows it.
	session.set_palette_locked(true)
	assert_str(session.merge_duplicate_colors()).is_empty()
	session.set_palette_color(1, Color.ORANGE)
	session.set_palette_locked(false)
	session.set_palette_color(5, Color.ORANGE)
	session.undo()
	session.undo()
	assert_str(_session().move_palette_entry(0, 0, true)).is_empty()


# Size and bit depth -------------------------------------------------------------

func test_shrinking_moves_pixels_to_the_closest_kept_colour() -> void:
	var session: EditorSession = _session()
	session.document.secondary_index = 4
	assert_str(session.resize_palette(3)).is_empty()
	assert_int(_palette(session).size()).is_equal(3)
	# Of black, red and green, OKLab finds blue closest to red and white to green.
	assert_array(_indices(session)).is_equal([1, 2, 1])
	assert_int(session.document.get_layer(1).get_index(7, 7)).is_equal(2)
	assert_int(session.document.secondary_index).is_equal(2)
	session.undo()
	assert_int(_palette(session).size()).is_equal(6)
	assert_array(_indices(session)).is_equal([1, 2, 3])
	assert_int(session.document.secondary_index).is_equal(4)
	assert_str(session.resize_palette(1)).is_not_empty()


func test_growing_adds_black_entries() -> void:
	var session: EditorSession = _session()
	session.resize_palette(256)
	assert_int(_palette(session).size()).is_equal(256)
	assert_that(_palette(session).get_color(255)).is_equal(Color.BLACK)
	session.undo()
	assert_int(_palette(session).size()).is_equal(6)


func test_bit_depth_with_and_without_snapping() -> void:
	var session: EditorSession = _session()
	session.set_palette_color(2, Color8(100, 150, 200))
	session.set_palette_bit_depth(4, false)
	assert_int(_palette(session).bit_depth).is_equal(4)
	assert_that(_palette(session).get_color(2)).is_equal(Color8(100, 150, 200))
	session.undo()
	session.set_palette_bit_depth(3, true)
	assert_that(_palette(session).get_color(2)).is_equal(Color8(109, 146, 182))
	session.undo()
	assert_int(_palette(session).bit_depth).is_equal(8)
	assert_that(_palette(session).get_color(2)).is_equal(Color8(100, 150, 200))


# Editor -------------------------------------------------------------------------

func _editor() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	screen.session.set_document(_session().document)
	screen.run_palette_item(MainScreen.PaletteItem.EDIT)
	return screen


func _click(grid: PaletteGrid, index: int, pressed: bool, shift: bool = false) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.shift_pressed = shift
	event.position = grid.cell_rect(index).get_center()
	grid._gui_input(event)


func test_grid_layout() -> void:
	var grid: PaletteGrid = auto_free(PaletteGrid.new())
	grid.palette = Palette.grayscale(20)
	assert_int(grid.index_at(Vector2(1, 1))).is_equal(0)
	assert_int(grid.index_at(Vector2(PaletteGrid.CELL * 3.5, PaletteGrid.CELL * 1.5))).is_equal(19)
	assert_int(grid.index_at(Vector2(PaletteGrid.CELL * 4.5, PaletteGrid.CELL * 1.5))).is_equal(-1)
	assert_int(grid.index_at(Vector2(-1, 5))).is_equal(-1)
	assert_float(grid.custom_minimum_size.y).is_equal(PaletteGrid.CELL * 2)


func test_editor_picks_entries_and_edits_colours() -> void:
	var screen: MainScreen = _editor()
	var editor: PaletteEditor = screen.palette_editor
	assert_bool(editor.visible).is_true()
	_click(editor.grid, 2, true)
	_click(editor.grid, 2, false)
	assert_int(editor.grid.selected).is_equal(2)
	assert_that(editor.picker.color).is_equal(Color.GREEN)
	editor.picker.color_changed.emit(Color.ORANGE)
	editor.picker.color_changed.emit(Color.PURPLE)
	assert_that(_palette(screen.session).get_color(2)).is_equal(Color.PURPLE)
	_click(editor.grid, 3, true)
	_click(editor.grid, 3, false)
	assert_int(screen.session.undo_stack.undo_count()).is_equal(1)
	editor.picker.color_changed.emit(Color.ORANGE)
	editor.hide()
	assert_int(screen.session.undo_stack.undo_count()).is_equal(2)


func test_editor_drag_moves_entries() -> void:
	var screen: MainScreen = _editor()
	var editor: PaletteEditor = screen.palette_editor
	_click(editor.grid, 1, true)
	_click(editor.grid, 4, false)
	assert_that(_palette(screen.session).get_color(4)).is_equal(Color.RED)
	assert_array(_indices(screen.session)).is_equal([4, 1, 2])
	assert_int(editor.grid.selected).is_equal(4)
	editor.set_remap(false)
	editor.get_button(&"move_left").pressed.emit()
	assert_that(_palette(screen.session).get_color(3)).is_equal(Color.RED)
	assert_array(_indices(screen.session)).is_equal([4, 1, 2])


func test_editor_ranges_drive_gradients_and_swaps() -> void:
	var screen: MainScreen = _editor()
	var editor: PaletteEditor = screen.palette_editor
	assert_bool(editor.get_button(&"gradient").disabled).is_true()
	_click(editor.grid, 0, true)
	_click(editor.grid, 0, false)
	_click(editor.grid, 4, true, true)
	_click(editor.grid, 4, false, true)
	assert_that(editor.grid.selected_range()).is_equal(Vector2i(0, 4))
	assert_bool(editor.get_button(&"gradient").disabled).is_false()
	editor.get_button(&"gradient").pressed.emit()
	assert_float(Oklab.from_color(_palette(screen.session).get_color(2)).x).is_equal_approx(0.5, 0.01)
	editor.get_button(&"swap").pressed.emit()
	assert_that(_palette(screen.session).get_color(0)).is_equal(Color.WHITE)


func test_editor_reports_and_locks() -> void:
	var screen: MainScreen = _editor()
	var editor: PaletteEditor = screen.palette_editor
	editor.find_unused()
	assert_array(Array(editor.grid.unused)).is_equal([0, 5])
	assert_str(editor.status).contains("2 unused")
	screen.session.set_palette_locked(true)
	assert_bool(editor.get_button(&"sort_hue").disabled).is_true()
	assert_bool(editor.get_button(&"merge").disabled).is_false()
	editor.picker.color_changed.emit(Color.ORANGE)
	assert_str(editor.status).is_equal(EditorSession.PROBLEM_LOCKED)
	assert_that(editor.picker.color).is_equal(Color.BLACK)
