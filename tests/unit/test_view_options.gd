extends GdUnitTestSuite
## Grids, tile preview, aspect correction and the View and Image menus.


func test_grid_lines_skip_the_outer_edges() -> void:
	var points: PackedVector2Array = GridOverlay.lines(Vector2i(4, 2), Vector2(16, 8), Vector2i.ONE)
	assert_array(Array(points)).is_equal([
		Vector2(4, 0), Vector2(4, 8), Vector2(8, 0), Vector2(8, 8), Vector2(12, 0), Vector2(12, 8),
		Vector2(0, 4), Vector2(16, 4)])


func test_cell_grid_lines_follow_the_cell_size() -> void:
	var points: PackedVector2Array = GridOverlay.lines(Vector2i(16, 16), Vector2(32, 64), Vector2i(4, 8))
	# Vertical lines at x = 4, 8, 12 (scale 2); one horizontal line at y = 8 (scale 4).
	assert_int(points.size()).is_equal(8)
	assert_that(points[0]).is_equal(Vector2(8, 0))
	assert_that(points[6]).is_equal(Vector2(0, 32))


func test_pixel_grid_shows_from_4x() -> void:
	var grid: GridOverlay = auto_free(GridOverlay.new())
	grid.document_size = Vector2i(10, 10)
	grid.pixel_grid = true
	grid.size = Vector2(30, 30)
	assert_bool(grid.pixel_grid_shown()).is_false()
	grid.size = Vector2(40, 80)
	assert_bool(grid.pixel_grid_shown()).is_true()
	grid.pixel_grid = false
	assert_bool(grid.pixel_grid_shown()).is_false()


func test_cell_size_is_clamped() -> void:
	var grid: GridOverlay = auto_free(GridOverlay.new())
	grid.cell_size = Vector2i(0, 999)
	assert_that(grid.cell_size).is_equal(Vector2i(1, GridOverlay.MAX_CELL_SIDE))


func _area(document: Document) -> CanvasArea:
	var area: CanvasArea = auto_free(CanvasArea.new())
	add_child(area)
	area.size = Vector2(800, 600)
	area.set_document(document)
	return area


func test_tile_mode_shows_three_by_three_around_the_same_pixels() -> void:
	var area: CanvasArea = _area(Document.create(Vector2i(100, 50)))
	var rect: Rect2 = Rect2(area.canvas.position, area.canvas.size)
	var pixel: Vector2i = area.screen_to_pixel(Vector2(17, 109))
	area.set_tile_mode(true)
	assert_that(area.canvas.size).is_equal(rect.size * 3.0)
	assert_that(area.canvas.position).is_equal(rect.position - rect.size)
	assert_that(Rect2(area.grid.position, area.grid.size)).is_equal(rect)
	assert_that(area.screen_to_pixel(Vector2(17, 109))).is_equal(pixel)
	var tiles: int = area.canvas.get_layer_views()[0].get_shader_material().get_shader_parameter("tiles")
	assert_int(tiles).is_equal(3)
	area.set_tile_mode(false)
	assert_that(area.canvas.size).is_equal(rect.size)


func test_reference_layers_cover_only_the_middle_tile() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var reference: Layer = document.new_layer("Trace", Layer.Kind.REFERENCE)
	document.add_layer(reference)
	var area: CanvasArea = _area(document)
	area.set_tile_mode(true)
	var view: LayerView = area.canvas.get_layer_view(reference)
	assert_float(view.anchor_left).is_equal_approx(1.0 / 3.0, 0.0001)
	assert_float(view.anchor_bottom).is_equal_approx(2.0 / 3.0, 0.0001)


func test_new_documents_start_with_aspect_correction() -> void:
	var area: CanvasArea = _area(Document.create(Vector2i(100, 100)))
	area.set_aspect_correction(false)
	assert_bool(area.is_aspect_correction()).is_false()
	area.set_document(Document.create(Vector2i(100, 100)))
	assert_bool(area.is_aspect_correction()).is_true()


func test_canvas_follows_a_resized_document() -> void:
	var document: Document = Document.create(Vector2i(100, 50))
	var area: CanvasArea = _area(document)
	var zoom: int = area.layout.zoom
	document.set_canvas(Vector2i(50, 100), [IndexImage.create(Vector2i(50, 100))] as Array[Image])
	assert_int(area.layout.zoom).is_equal(zoom)
	assert_that(area.canvas.size).is_equal(Vector2(50, 100) * zoom)
	assert_that(area.grid.document_size).is_equal(Vector2i(50, 100))


func test_view_menu_toggles() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var area: CanvasArea = screen.canvas_area
	assert_bool(area.grid.pixel_grid).is_true()
	screen.run_view_item(MainScreen.ViewItem.PIXEL_GRID)
	assert_bool(area.grid.pixel_grid).is_false()
	screen.run_view_item(MainScreen.ViewItem.CELL_GRID)
	assert_bool(area.grid.cell_grid).is_true()
	screen.run_view_item(MainScreen.ViewItem.ASPECT_CORRECTION)
	assert_bool(area.is_aspect_correction()).is_false()
	screen.run_view_item(MainScreen.ViewItem.TILE_MODE)
	assert_bool(screen.session.tile_mode).is_true()
	assert_bool(area.tile_mode).is_true()
	# Cell grid size and colour are preferences now (test_preferences.gd).
	var menu: PopupMenu = screen.find_child("View", true, false) as PopupMenu
	for at: int in menu.item_count:
		assert_str(menu.get_item_text(at)).not_contains("Cell Grid Size")
		assert_str(menu.get_item_text(at)).not_contains("Cell Grid Colour")


func test_image_menu_runs_canvas_operations() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	screen.run_image_item(MainScreen.ImageItem.ROTATE_CLOCKWISE)
	assert_that(screen.session.document.size).is_equal(Vector2i(200, 320))
	screen.run_image_item(MainScreen.ImageItem.FLIP_VERTICAL)
	assert_int(screen.session.undo_stack.undo_count()).is_equal(2)


func test_resize_dialog_reports_size_and_anchor() -> void:
	var dialog: ResizeCanvasDialog = auto_free(ResizeCanvasDialog.new())
	dialog.prepare(Vector2i(320, 200))
	assert_that(dialog.get_anchor()).is_equal(Vector2i.ZERO)
	var seen: Array[String] = []
	dialog.resize_requested.connect(func(size: Vector2i, anchor: Vector2i) -> void:
		seen.append("%s %s" % [size, anchor]))
	dialog.set_size_choice(Vector2i(400, 300))
	dialog.set_anchor(Vector2i(1, -1))
	dialog.confirmed.emit()
	assert_array(seen).is_equal(["(400, 300) (1, -1)"])


func test_size_fields_are_wide_with_the_unit_beside_them() -> void:
	var dialog: ResizeCanvasDialog = auto_free(ResizeCanvasDialog.new())
	var width: SpinBox = dialog.find_child("Width", true, false) as SpinBox
	assert_str(width.suffix).is_empty()
	assert_float(width.custom_minimum_size.x).is_greater_equal(ResizeCanvasDialog.SIZE_FIELD_WIDTH)
	assert_str((dialog.find_child("WidthUnit", true, false) as Label).text).is_equal("px")


func test_scale_dialog_keeps_proportions_in_pixels() -> void:
	var dialog: ScaleImageDialog = auto_free(ScaleImageDialog.new())
	add_child(dialog)
	dialog.prepare(Vector2i(320, 200))
	var width: SpinBox = dialog.find_child("Width", true, false) as SpinBox
	var height: SpinBox = dialog.find_child("Height", true, false) as SpinBox
	width.value = 640
	assert_float(height.value).is_equal(400.0)
	height.value = 100
	assert_float(width.value).is_equal(160.0)
	dialog.set_keep_proportions(false)
	width.value = 300
	assert_float(height.value).is_equal(100.0)
	var seen: Array[Vector2i] = []
	dialog.scale_requested.connect(func(size: Vector2i) -> void: seen.append(size))
	dialog.confirmed.emit()
	assert_array(seen).is_equal([Vector2i(300, 100)])


func test_scale_dialog_works_in_percent_too() -> void:
	var dialog: ScaleImageDialog = auto_free(ScaleImageDialog.new())
	add_child(dialog)
	dialog.prepare(Vector2i(320, 200))
	var width: SpinBox = dialog.find_child("Width", true, false) as SpinBox
	var height: SpinBox = dialog.find_child("Height", true, false) as SpinBox
	var unit: Label = dialog.find_child("HeightUnit", true, false) as Label
	width.value = 640
	dialog.set_unit(ScaleImageDialog.Unit.PERCENT)
	# The same size, shown in percent.
	assert_str(unit.text).is_equal("%")
	assert_float(width.value).is_equal(200.0)
	assert_float(height.value).is_equal(200.0)
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(640, 400))
	width.value = 50
	assert_float(height.value).is_equal(50.0)
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(160, 100))
	# Never past the largest canvas.
	width.value = 1000
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(Document.MAX_SIDE, Document.MAX_SIDE))
	width.value = 50
	dialog.set_unit(ScaleImageDialog.Unit.PIXELS)
	assert_str(unit.text).is_equal("px")
	assert_float(width.value).is_equal(160.0)
	assert_float(height.value).is_equal(100.0)
	# The unit stays for the next time.
	dialog.set_unit(ScaleImageDialog.Unit.PERCENT)
	dialog.prepare(Vector2i(64, 64))
	assert_float(width.value).is_equal(100.0)


func test_image_menu_opens_the_scale_dialog() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	var image: PopupMenu = screen.find_child("Image", true, false) as PopupMenu
	assert_str(image.get_item_text(image.get_item_index(MainScreen.ImageItem.SCALE))).is_equal("Scale Image…")
	screen.run_image_item(MainScreen.ImageItem.SCALE)
	var dialog: ScaleImageDialog = screen.find_child("ScaleImage", true, false) as ScaleImageDialog
	assert_bool(dialog.visible).is_true()
	dialog.set_size_choice(Vector2i(640, 400))
	dialog.confirmed.emit()
	assert_that(screen.session.document.size).is_equal(Vector2i(640, 400))
