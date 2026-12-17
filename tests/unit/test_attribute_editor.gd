extends GdUnitTestSuite
## M7-08: the ZX Spectrum's attribute view and editor. Each 8×8 cell's ink and
## paper are kept in the document (TargetCells) beside the pixels: the pixels say
## which colours show, the kept colours which one is ink (and the ink of a cell all
## paper). The "Ink & Paper" view shows and edits them with BRIGHT and FLASH, and
## the Attribute tool paints them onto cells.

const BLACK: int = 0
const BLUE: int = 1
const RED: int = 2
const GREEN: int = 4
const YELLOW: int = 6
const WHITE: int = 7
const BRIGHT_RED: int = 10
const BRIGHT_WHITE: int = 15


func before_test() -> void:
	AppSettings.folder = create_temp_dir("attribute_editor")


func after_test() -> void:
	AppSettings.folder = "user://"


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	return session


func _paint(layer: Layer, rect: Rect2i, index: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			layer.set_pixel(x, y, index)
	layer.mark_changed(rect)


func _picture(size: Vector2i, fill: int) -> Image:
	var picture: Image = Image.create_empty(size.x, size.y, false, IndexImage.FORMAT)
	picture.fill(IndexImage.encode(fill, IndexImage.OPAQUE))
	return picture


func _put(picture: Image, rect: Rect2i, index: int) -> void:
	picture.fill_rect(rect, IndexImage.encode(index, IndexImage.OPAQUE))


func _shown(picture: Image, cells: TargetCells = null) -> AttributePicture:
	var kept: TargetCells = cells if cells != null else TargetCells.make(picture.get_size(), Vector2i(8, 8), 2)
	return AttributePicture.new(picture, 0, BuiltinPalettes.make(&"zx_spectrum").get_colors(), kept)


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _view() -> SpectrumAttributeView:
	return SpectrumAttributeView.new()


# Cells kept -------------------------------------------------------------------------

func test_cells_keep_flags_and_colours_per_cell() -> void:
	var cells: TargetCells = TargetCells.make(Vector2i(20, 12), Vector2i(8, 8), 2)
	assert_object(cells.grid).is_equal(Vector2i(3, 2))
	assert_bool(cells.is_empty()).is_true()
	assert_int(cells.cell_at(Vector2i(17, 9))).is_equal(5)
	assert_int(cells.cell_at(Vector2i(24, 0))).is_equal(-1)
	assert_object(cells.cells_in(Rect2i(7, 7, 2, 2))).is_equal(Rect2i(0, 0, 2, 2))
	cells.set_colors(5, PackedInt32Array([RED, -1]))
	cells.set_flags(1, TargetCells.FLAG_FLASH)
	assert_bool(cells.is_empty()).is_false()
	assert_array(Array(cells.colors_at(Vector2i(17, 9)))).contains_exactly([RED, -1])
	assert_int(cells.flags_at(Vector2i(9, 0))).is_equal(TargetCells.FLAG_FLASH)
	var other: TargetCells = cells.copy()
	assert_bool(other.equals(cells)).is_true()
	assert_object(other.changed_area(cells, Vector2i(20, 12))).is_equal(Rect2i())
	other.set_colors(0, PackedInt32Array([BLUE, WHITE]))
	assert_object(other.changed_area(cells, Vector2i(20, 12))).is_equal(Rect2i(0, 0, 8, 8))
	# Read back: the byte counts must fit the grid.
	assert_object(TargetCells.of(Vector2i(20, 12), Vector2i(8, 8), cells.flags, cells.colors)).is_not_null()
	assert_object(TargetCells.of(Vector2i(40, 12), Vector2i(8, 8), cells.flags, cells.colors)).is_null()
	assert_object(TargetCells.of(Vector2i(20, 12), Vector2i.ZERO, cells.flags, cells.colors)).is_null()


func test_cells_turn_with_the_canvas() -> void:
	var cells: TargetCells = TargetCells.make(Vector2i(16, 8), Vector2i(8, 4), 2)
	cells.set_colors(0, PackedInt32Array([RED, WHITE]))
	cells.set_flags(0, TargetCells.FLAG_FLASH)
	var flipped: TargetCells = cells.turned(Vector2i(16, 8), func(grid: Image) -> void: grid.flip_x(), false)
	assert_array(Array(flipped.colors_at(Vector2i(8, 0)))).contains_exactly([RED, WHITE])
	assert_int(flipped.flags_at(Vector2i(8, 0))).is_equal(TargetCells.FLAG_FLASH)
	var turned: TargetCells = cells.turned(Vector2i(16, 8),
		func(grid: Image) -> void: grid.rotate_90(CLOCKWISE), true)
	# 8×4 cells turn to 4×8; the top left cell goes to the top right.
	assert_object(turned.cell).is_equal(Vector2i(4, 8))
	assert_object(turned.grid).is_equal(Vector2i(2, 2))
	assert_array(Array(turned.colors_at(Vector2i(4, 0)))).contains_exactly([RED, WHITE])
	# Cells that do not tile the canvas cannot follow it.
	assert_object(cells.turned(Vector2i(17, 8), func(grid: Image) -> void: grid.flip_x(), false)).is_null()


# The view ---------------------------------------------------------------------------

func test_the_view_lists_ink_paper_bright_and_flash() -> void:
	var mode: TargetMode = TargetProfiles.find(ZxSpectrumProfile.ID).get_mode(&"screen")
	assert_str(String(mode.attribute_views[0].id)).is_equal("ink_paper")
	assert_str(mode.attribute_views[0].name).is_equal("Ink & Paper")
	assert_object(mode.attribute_cell).is_equal(Vector2i(8, 8))
	assert_int(mode.kept_colors).is_equal(2)
	var view: SpectrumAttributeView = _view()
	assert_array(view.fields().map(func(field: AttributeField) -> String: return field.name)) \
		.contains_exactly(["Ink", "Paper", "Bright", "Flash"])
	for field: int in 4:
		assert_bool(view.can_edit(field)).is_true()


func test_without_kept_colours_the_paper_is_the_colour_most_pixels_show() -> void:
	var picture: Image = _picture(Vector2i(16, 8), WHITE)
	_put(picture, Rect2i(1, 1, 3, 3), RED)
	_put(picture, Rect2i(8, 0, 8, 8), BRIGHT_RED)
	var shown: AttributePicture = _shown(picture)
	var view: SpectrumAttributeView = _view()
	assert_array(Array(view.values(shown, Vector2i(0, 0)))).contains_exactly([RED, WHITE, 0, 0])
	assert_str(view.describe(shown, Vector2i(0, 0))).is_equal("Ink 2, Paper 7, Bright 0, Flash 0")
	# One colour: it is the paper, and there is no ink yet.
	assert_array(Array(view.values(shown, Vector2i(9, 0)))).contains_exactly([-1, BRIGHT_RED, 1, 0])
	assert_str(view.describe(shown, Vector2i(9, 0))).is_equal("Ink -, Paper 10, Bright 1, Flash 0")


func test_kept_colours_say_which_is_the_ink() -> void:
	var picture: Image = _picture(Vector2i(16, 8), WHITE)
	_put(picture, Rect2i(0, 0, 8, 6), RED)
	_put(picture, Rect2i(8, 0, 8, 8), WHITE)
	var cells: TargetCells = TargetCells.make(Vector2i(16, 8), Vector2i(8, 8), 2)
	cells.set_colors(0, PackedInt32Array([RED, WHITE]))
	cells.set_colors(1, PackedInt32Array([BLUE, WHITE]))
	var shown: AttributePicture = _shown(picture, cells)
	var view: SpectrumAttributeView = _view()
	# Red is used most, but it is the ink.
	assert_array(Array(view.values(shown, Vector2i(0, 0)))).contains_exactly([RED, WHITE, 0, 0])
	# A cell all paper keeps its ink.
	assert_array(Array(view.values(shown, Vector2i(8, 0)))).contains_exactly([BLUE, WHITE, 0, 0])
	# A colour neither kept takes the place of the one that went.
	_put(picture, Rect2i(8, 0, 8, 8), GREEN)
	_put(picture, Rect2i(8, 0, 2, 2), BLUE)
	assert_array(Array(view.values(_shown(picture, cells), Vector2i(8, 0)))).contains_exactly([BLUE, GREEN, 0, 0])
	# The pixels say BRIGHT; with only black, the kept colours do.
	var dark: Image = _picture(Vector2i(8, 8), BLACK)
	var bright_cells: TargetCells = TargetCells.make(Vector2i(8, 8), Vector2i(8, 8), 2)
	bright_cells.set_colors(0, PackedInt32Array([BRIGHT_RED, 8]))
	assert_array(Array(view.values(_shown(dark, bright_cells), Vector2i.ZERO))).contains_exactly([BRIGHT_RED, 8, 1, 0])


func test_painting_the_ink_changes_only_ink_pixels() -> void:
	var picture: Image = _picture(Vector2i(8, 8), WHITE)
	_put(picture, Rect2i(2, 2, 2, 2), RED)
	var shown: AttributePicture = _shown(picture)
	var view: SpectrumAttributeView = _view()
	assert_bool(view.set_value(shown, Vector2i(5, 5), SpectrumAttributeView.INK, GREEN)).is_true()
	assert_int(shown.index_at(2, 2)).is_equal(GREEN)
	assert_int(shown.index_at(0, 0)).is_equal(WHITE)
	assert_array(Array(shown.cells.colors_at(Vector2i.ZERO))).contains_exactly([GREEN, WHITE])
	# The same again changes nothing.
	assert_bool(view.set_value(shown, Vector2i(5, 5), SpectrumAttributeView.INK, GREEN)).is_false()
	# Paper: the other pixels.
	assert_bool(view.set_value(shown, Vector2i.ZERO, SpectrumAttributeView.PAPER, BLUE)).is_true()
	assert_int(shown.index_at(0, 0)).is_equal(BLUE)
	assert_int(shown.index_at(3, 3)).is_equal(GREEN)


func test_bright_moves_both_colours_to_one_half() -> void:
	var picture: Image = _picture(Vector2i(8, 8), WHITE)
	_put(picture, Rect2i(0, 0, 2, 2), RED)
	var shown: AttributePicture = _shown(picture)
	var view: SpectrumAttributeView = _view()
	assert_bool(view.set_value(shown, Vector2i.ZERO, SpectrumAttributeView.BRIGHT, 1)).is_true()
	assert_int(shown.index_at(0, 0)).is_equal(BRIGHT_RED)
	assert_int(shown.index_at(7, 7)).is_equal(BRIGHT_WHITE)
	# A colour asked for brings its half, unless BRIGHT is asked for too.
	assert_bool(view.set_value(shown, Vector2i.ZERO, SpectrumAttributeView.INK, GREEN)).is_true()
	assert_int(shown.index_at(0, 0)).is_equal(GREEN)
	assert_int(shown.index_at(7, 7)).is_equal(WHITE)
	assert_bool(view.paint(shown, Vector2i.ZERO, PackedInt32Array([YELLOW, -1, 1, -1]))).is_true()
	assert_int(shown.index_at(0, 0)).is_equal(YELLOW + 8)
	assert_int(shown.index_at(7, 7)).is_equal(BRIGHT_WHITE)


func test_flash_is_kept_in_the_cells() -> void:
	var shown: AttributePicture = _shown(_picture(Vector2i(16, 8), WHITE))
	var view: SpectrumAttributeView = _view()
	assert_bool(view.set_value(shown, Vector2i(9, 0), SpectrumAttributeView.FLASH, 1)).is_true()
	assert_int(shown.cells.flags_at(Vector2i(9, 0))).is_equal(TargetCells.FLAG_FLASH)
	assert_int(shown.cells.flags_at(Vector2i(0, 0))).is_equal(0)
	assert_int(view.values(shown, Vector2i(9, 0))[SpectrumAttributeView.FLASH]).is_equal(1)
	assert_bool(view.set_value(shown, Vector2i(9, 0), SpectrumAttributeView.FLASH, 0)).is_true()
	assert_bool(shown.cells.is_empty()).is_false()


func test_painting_mends_a_broken_cell() -> void:
	var picture: Image = _picture(Vector2i(8, 8), WHITE)
	_put(picture, Rect2i(0, 0, 4, 2), RED)
	_put(picture, Rect2i(0, 4, 2, 2), GREEN)
	var shown: AttributePicture = _shown(picture)
	assert_bool(_view().paint(shown, Vector2i.ZERO, PackedInt32Array([BLUE, YELLOW, -1, -1]))).is_true()
	var mode: TargetMode = TargetProfiles.find(ZxSpectrumProfile.ID).get_mode(&"screen")
	assert_array(mode.rules[0].check(shown.picture, 0, Rect2i(0, 0, 8, 8))).is_empty()
	assert_int(shown.index_at(0, 0)).is_equal(BLUE)
	assert_int(shown.index_at(0, 4)).is_equal(YELLOW)


func test_the_view_draws_paper_with_an_ink_square() -> void:
	var picture: Image = _picture(Vector2i(16, 8), WHITE)
	_put(picture, Rect2i(0, 0, 1, 1), RED)
	var shown: AttributePicture = _shown(picture)
	shown.cells.set_flags(0, TargetCells.FLAG_FLASH)
	var into: Image = Image.create_empty(16, 8, false, Image.FORMAT_RGBA8)
	_view().render(shown, Rect2i(0, 0, 16, 8), into)
	assert_object(into.get_pixel(0, 0)).is_equal(shown.color_of(WHITE))
	assert_object(into.get_pixel(2, 2)).is_equal(shown.color_of(RED))
	# FLASH: the square is a checkerboard.
	assert_object(into.get_pixel(3, 2)).is_equal(shown.color_of(WHITE))
	# A cell with no ink is all paper.
	assert_object(into.get_pixel(10, 2)).is_equal(shown.color_of(WHITE))


func test_a_one_colour_cell_flashes_to_its_kept_ink() -> void:
	var cells: TargetCells = TargetCells.make(Vector2i(8, 8), Vector2i(8, 8), 2)
	cells.set_colors(0, PackedInt32Array([RED, WHITE]))
	var shown: AttributePicture = _shown(_picture(Vector2i(8, 8), WHITE), cells)
	var into: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	_view().render_flash(shown, Rect2i(0, 0, 8, 8), into)
	assert_object(into.get_pixel(4, 4)).is_equal(shown.color_of(RED))


# Editing in the session --------------------------------------------------------------

func test_set_attribute_edits_pixels_and_cells_in_one_step() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), Rect2i(0, 0, 8, 8), WHITE)
	session.attributes.show_view(&"ink_paper")
	assert_str(session.set_attribute(Vector2i(3, 3), SpectrumAttributeView.INK, RED)).is_empty()
	assert_array(Array(session.attributes.values(Vector2i(3, 3)))).contains_exactly([RED, WHITE, 0, 0])
	assert_str(session.attributes.describe(Vector2i(3, 3))).is_equal("Ink 2, Paper 7, Bright 0, Flash 0")
	assert_str(session.set_attribute(Vector2i(3, 3), SpectrumAttributeView.FLASH, 1)).is_empty()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_true()
	# The cell is all paper, yet it flashes to its ink.
	assert_object(session.flash.get_image().get_pixel(4, 4)).is_equal(
		AttributePicture.of(session.document, session.target_choice().mode).color_of(RED))
	assert_bool(session.undo()).is_true()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_false()
	assert_bool(session.undo()).is_true()
	assert_array(Array(session.attributes.values(Vector2i(3, 3)))).contains_exactly([-1, WHITE, 0, 0])


func test_the_tool_paints_each_cell_it_crosses_in_one_step() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 24, 8), WHITE)
	_paint(layer, Rect2i(1, 1, 2, 2), BLACK)
	_paint(layer, Rect2i(9, 1, 2, 2), BLACK)
	session.document.primary_index = RED
	session.document.secondary_index = YELLOW
	assert_bool(session.tools.select(&"attribute")).is_true()
	var steps: int = session.undo_stack.undo_count()
	session.press(Vector2i(2, 2), Tool.Ink.PRIMARY)
	session.drag(Vector2i(20, 3))
	session.release(Vector2i(20, 3), Tool.Ink.PRIMARY)
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 1)
	# White is the paper (most pixels), black the ink.
	assert_int(layer.get_index(1, 1)).is_equal(RED)
	assert_int(layer.get_index(0, 0)).is_equal(YELLOW)
	assert_int(layer.get_index(9, 1)).is_equal(RED)
	assert_int(layer.get_index(20, 6)).is_equal(YELLOW)
	assert_int(layer.get_index(30, 6)).is_equal(0)
	assert_array(Array(session.target_cells().colors_at(Vector2i(16, 0)))).contains_exactly([RED, YELLOW])
	assert_bool(session.undo()).is_true()
	assert_int(layer.get_index(1, 1)).is_equal(BLACK)
	assert_object(session.document.target_cells).is_null()


func test_the_tool_options_choose_what_it_paints() -> void:
	var session: EditorSession = _session()
	session.document.primary_index = RED
	session.document.secondary_index = WHITE
	var tool: AttributeTool = session.tools.get_tool(&"attribute") as AttributeTool
	assert_array(Array(tool.wanted(session, Tool.Ink.PRIMARY))).contains_exactly([RED, WHITE, -1, -1])
	assert_array(Array(tool.wanted(session, Tool.Ink.SECONDARY))).contains_exactly([WHITE, RED, -1, -1])
	tool.paint_paper = false
	tool.bright = AttributeTool.Change.ON
	tool.flash = AttributeTool.Change.OFF
	assert_array(Array(tool.wanted(session, Tool.Ink.PRIMARY))).contains_exactly([RED, -1, 1, 0])
	tool.paint_ink = false
	assert_array(Array(tool.wanted(session, Tool.Ink.PRIMARY))).contains_exactly([-1, -1, 1, 0])
	assert_int(tool.get_options().size()).is_equal(4)
	# The status bar shows the cell's values while the tool is chosen.
	assert_str(session.describe_attributes(Vector2i(1, 1))).is_empty()
	assert_bool(session.tools.select(&"attribute")).is_true()
	assert_str(session.describe_attributes(Vector2i(1, 1))).is_equal("Ink -, Paper 0, Bright 0, Flash 0")
	# Without a target there is nothing to paint.
	var plain: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_object(plain.paint_view()).is_null()
	assert_array(Array(tool.wanted(plain, Tool.Ink.PRIMARY))).is_empty()


func test_alt_click_picks_the_cell_s_ink_and_paper() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 8, 8), WHITE)
	_paint(layer, Rect2i(0, 0, 2, 2), BLUE)
	assert_bool(session.tools.select(&"attribute")).is_true()
	session.tools.set_modifiers(false, true)
	session.press(Vector2i(6, 6), Tool.Ink.PRIMARY)
	session.release(Vector2i(6, 6), Tool.Ink.PRIMARY)
	session.tools.set_modifiers(false, false)
	assert_int(session.document.primary_index).is_equal(BLUE)
	assert_int(session.document.secondary_index).is_equal(WHITE)
	assert_int(layer.get_index(6, 6)).is_equal(WHITE)


func test_locked_layers_are_reported() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 8, 8), WHITE)
	layer.locked = true
	var problems: Array[String] = []
	session.problem_found.connect(func(problem: String) -> void: problems.append(problem))
	assert_bool(session.tools.select(&"attribute")).is_true()
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.release(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_array(problems).contains_exactly([EditorSession.PROBLEM_LOCKED_PIXELS])
	assert_int(layer.get_index(1, 1)).is_equal(WHITE)


func test_flips_carry_the_kept_colours() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), Rect2i(0, 0, 8, 8), WHITE)
	session.attributes.show_view(&"ink_paper")
	assert_str(session.set_attribute(Vector2i.ZERO, SpectrumAttributeView.INK, RED)).is_empty()
	assert_bool(session.flip_canvas(true)).is_true()
	assert_array(Array(session.target_cells().colors_at(Vector2i(250, 0)))).contains_exactly([RED, WHITE])


# Interface and file -------------------------------------------------------------------

func test_the_tool_is_greyed_out_without_attributes() -> void:
	var screen: MainScreen = _screen()
	var button: Button = screen.toolbox.get_button(&"attribute")
	assert_object(button).is_not_null()
	assert_str(button.tooltip_text).is_equal("Attribute (A)")
	assert_bool(button.disabled).is_true()
	assert_str(screen.session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	assert_bool(button.disabled).is_false()


func test_kept_colours_are_saved_and_read() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), Rect2i(0, 0, 8, 8), WHITE)
	session.attributes.show_view(&"ink_paper")
	assert_str(session.set_attribute(Vector2i.ZERO, SpectrumAttributeView.INK, RED)).is_empty()
	var path: String = ProjectSettings.globalize_path(create_temp_dir("cells_file").path_join("cells.pforge"))
	assert_str(DocumentFile.write(session.document, path)).is_empty()
	var loaded: LoadResult = DocumentFile.read(path)
	assert_bool(loaded.is_ok()).override_failure_message(loaded.error).is_true()
	assert_array(Array(loaded.warnings)).is_empty()
	assert_array(Array(loaded.document.target_cells.colors_at(Vector2i(3, 3)))).contains_exactly([RED, WHITE])
	assert_int(MigrationChain.LATEST).is_greater_equal(6)
