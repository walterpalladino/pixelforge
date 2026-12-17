extends GdUnitTestSuite
## M7-05: the attribute view framework. A target mode lists AttributeViews; the
## editor draws the chosen one over the canvas (AttributeRenderer, kept up to
## date as pixels change), the status bar says the values of the cell under the
## pointer, and EditorSession.set_attribute() edits them in one undo step.
## Uses TestTarget (tests/support/test_target.gd): mode "cells" (2 colours per
## 8×8 cell: black, red, green, white) has the views "cell_colors" and "index".


func before_test() -> void:
	TargetProfiles.register(TestTarget.new())
	AppSettings.folder = create_temp_dir("attributes")


func after_test() -> void:
	TargetProfiles.unregister(TestTarget.ID)
	AppSettings.folder = "user://"


func _session(mode: StringName = &"cells") -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(TestTarget.ID, mode, &"screen")).is_empty()
	return session


func _paint(layer: Layer, rect: Rect2i, index: int) -> void:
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


# Views ------------------------------------------------------------------------------

func test_cells_are_found_and_grown() -> void:
	var view: AttributeView = AttributeView.new(&"v", "V", Vector2i(8, 8))
	var size: Vector2i = Vector2i(20, 12)
	assert_object(view.cell_rect(Vector2i(9, 3), size)).is_equal(Rect2i(8, 0, 8, 8))
	assert_object(view.cell_rect(Vector2i(17, 10), size)).is_equal(Rect2i(16, 8, 4, 4))
	assert_object(view.cells_of(Rect2i(7, 7, 2, 2), size)).is_equal(Rect2i(0, 0, 16, 12))
	assert_object(view.cells_of(Rect2i(30, 30, 2, 2), size)).is_equal(Rect2i())
	assert_bool(view.can_edit(0)).is_false()


func test_fields_are_typed() -> void:
	var flag: AttributeField = AttributeField.new(&"bright", "Bright", AttributeField.Kind.FLAG, 9)
	assert_int(flag.maximum).is_equal(1)
	var colour: AttributeField = AttributeField.new(&"ink", "Ink")
	assert_int(colour.kind).is_equal(AttributeField.Kind.COLOR)
	assert_int(colour.maximum).is_equal(255)


func test_the_cell_colours_view_lists_colours_most_used_first() -> void:
	var view: CellColorsView = CellColorsView.new(Vector2i(4, 4), 2)
	var picture: Image = Image.create_empty(8, 4, false, IndexImage.FORMAT)
	for x: int in 3:
		picture.set_pixel(x, 0, IndexImage.encode(5, IndexImage.OPAQUE))
	assert_array(Array(view.values(AttributePicture.new(picture, 0), Vector2i(1, 1)))).contains_exactly([0, 5])
	assert_array(Array(view.values(AttributePicture.new(picture, 0), Vector2i(5, 1)))).contains_exactly([0, -1])
	assert_str(view.describe(AttributePicture.new(picture, 0), Vector2i(1, 1))).is_equal("Colours 0, 5")
	assert_str(view.describe(AttributePicture.new(picture, 0), Vector2i(5, 1))).is_equal("Colours 0")
	assert_array(view.fields().map(func(field: AttributeField) -> String: return field.name)) \
		.contains_exactly(["Colour 1", "Colour 2"])
	# A free background is the document's: left out.
	var free: CellColorsView = CellColorsView.new(Vector2i(4, 4), 2, true)
	assert_array(Array(free.values(AttributePicture.new(picture, 0), Vector2i(1, 1)))).contains_exactly([5, -1])


func test_the_cell_colours_view_draws_a_band_per_colour() -> void:
	var view: CellColorsView = CellColorsView.new(Vector2i(4, 4), 2)
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.RED, Color.GREEN, Color.WHITE])
	var picture: Image = Image.create_empty(8, 4, false, IndexImage.FORMAT)
	for x: int in 4:
		for y: int in 3:
			picture.set_pixel(x, y, IndexImage.encode(2, IndexImage.OPAQUE))
	var into: Image = Image.create_empty(8, 4, false, Image.FORMAT_RGBA8)
	view.render(AttributePicture.new(picture, 0, colors), Rect2i(1, 1, 1, 1), into)
	# Green is used most: the top half; black the bottom half.
	assert_object(into.get_pixel(0, 0)).is_equal(Color.GREEN)
	assert_object(into.get_pixel(3, 1)).is_equal(Color.GREEN)
	assert_object(into.get_pixel(0, 2)).is_equal(Color.BLACK)
	# Only the cells asked for are drawn.
	assert_float(into.get_pixel(5, 0).a).is_equal(0.0)
	view.render(AttributePicture.new(picture, 3, colors), Rect2i(0, 0, 8, 4), into)
	# The other cell shows only the background (white): both bands.
	assert_object(into.get_pixel(5, 0)).is_equal(Color.WHITE)
	assert_object(into.get_pixel(5, 3)).is_equal(Color.WHITE)


func test_editing_a_cell_colour_recolours_its_pixels() -> void:
	var view: CellColorsView = CellColorsView.new(Vector2i(4, 4), 2)
	var picture: Image = Image.create_empty(8, 4, false, IndexImage.FORMAT)
	picture.set_pixel(1, 1, IndexImage.encode(5, IndexImage.OPAQUE))
	picture.set_pixel(6, 1, IndexImage.encode(5, IndexImage.OPAQUE))
	assert_bool(view.can_edit(1)).is_true()
	assert_bool(view.can_edit(2)).is_false()
	# Colour 1 is the background (15 pixels); colour 2 is 5.
	var shown: AttributePicture = AttributePicture.new(picture, 0)
	assert_bool(view.set_value(shown, Vector2i(0, 0), 1, 7)).is_true()
	assert_int(IndexImage.get_index(shown.picture, 1, 1)).is_equal(7)
	assert_int(IndexImage.get_index(shown.picture, 6, 1)).is_equal(5)
	assert_bool(view.set_value(shown, Vector2i(0, 0), 0, 3)).is_true()
	assert_int(IndexImage.get_index(shown.picture, 0, 0)).is_equal(3)
	assert_int(IndexImage.get_coverage(shown.picture, 0, 0)).is_equal(IndexImage.OPAQUE)
	assert_int(IndexImage.get_coverage(shown.picture, 4, 0)).is_equal(IndexImage.TRANSPARENT)
	# The same value, or a colour the cell lacks, changes nothing.
	assert_bool(view.set_value(shown, Vector2i(0, 0), 0, 3)).is_false()
	var empty: Image = Image.create_empty(4, 4, false, IndexImage.FORMAT)
	assert_bool(view.set_value(AttributePicture.new(empty, 0), Vector2i(1, 1), 1, 2)).is_false()


# Renderer ---------------------------------------------------------------------------

func test_no_view_is_shown_until_chosen() -> void:
	var session: EditorSession = _session()
	var attributes: AttributeRenderer = session.attributes
	assert_array(attributes.views().map(func(view: AttributeView) -> StringName: return view.id)) \
		.contains_exactly([&"cell_colors", &"index"])
	assert_object(attributes.get_view()).is_null()
	assert_object(attributes.get_image()).is_null()
	assert_str(attributes.describe(Vector2i(1, 1))).is_empty()
	assert_bool(attributes.show_view(&"missing")).is_false()
	assert_bool(attributes.show_view(&"cell_colors")).is_true()
	assert_object(attributes.get_image().get_size()).is_equal(Vector2i(32, 16))
	assert_bool(attributes.show_view(&"")).is_false()
	var plain: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_array(plain.attributes.views()).is_empty()
	assert_bool(plain.attributes.show_view(&"cell_colors")).is_false()


func test_the_picture_follows_the_pixels() -> void:
	var session: EditorSession = _session()
	var attributes: AttributeRenderer = session.attributes
	attributes.show_view(&"cell_colors")
	var changes: Array[int] = [0]
	attributes.changed.connect(func() -> void: changes[0] += 1)
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(8, 0, 8, 5), 1)
	_paint(layer, Rect2i(9, 6, 1, 1), 2)
	# Gathered and drawn once.
	var image: Image = attributes.get_image()
	assert_int(changes[0]).is_equal(1)
	assert_object(image.get_pixel(8, 0)).is_equal(Color.RED)
	assert_object(image.get_pixel(15, 7)).is_equal(Color.BLACK)
	assert_object(image.get_pixel(0, 0)).is_equal(Color.BLACK)
	assert_str(attributes.describe(Vector2i(12, 3))).is_equal("Colours 1, 0")
	# Hidden layers do not show.
	layer.visible = false
	assert_object(attributes.get_image().get_pixel(8, 0)).is_equal(Color.BLACK)
	layer.visible = true
	# A view per pixel.
	attributes.show_view(&"index")
	assert_object(attributes.get_image().get_pixel(9, 6)).is_equal(Color8(170, 170, 170))
	assert_array(Array(attributes.values(Vector2i(9, 6)))).contains_exactly([2])


func test_the_view_follows_the_target() -> void:
	var session: EditorSession = _session()
	session.attributes.show_view(&"index")
	assert_str(session.new_target_document(TestTarget.ID, &"multi", &"screen")).is_empty()
	# Multi has no "index" view.
	assert_object(session.attributes.get_view()).is_null()
	assert_str(session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	assert_str(String(session.attributes.get_view().id)).is_equal("index")


func test_set_attribute_writes_to_the_layers_in_one_undo_step() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 8, 5), 1)
	assert_str(session.set_attribute(Vector2i(1, 1), 0, 2)).is_equal("No attribute view is shown.")
	session.attributes.show_view(&"cell_colors")
	var steps: int = session.undo_stack.undo_count()
	# Colour 1 of cell 0 is red (40 pixels): green now. Colour 2 is the background.
	assert_str(session.set_attribute(Vector2i(1, 1), 0, 2)).is_empty()
	assert_int(_index(layer, 3, 3)).is_equal(2)
	assert_int(_index(layer, 3, 6)).is_equal(-1)
	assert_str(session.set_attribute(Vector2i(1, 1), 1, 3)).is_empty()
	assert_int(_index(layer, 3, 6)).is_equal(3)
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 2)
	assert_str(session.undo_stack.undo_label()).is_equal("Change Colour 2")
	session.undo_stack.undo()
	session.undo_stack.undo()
	assert_int(_index(layer, 3, 3)).is_equal(1)
	assert_int(_index(layer, 3, 6)).is_equal(-1)
	session.attributes.show_view(&"index")
	assert_str(session.set_attribute(Vector2i(1, 1), 0, 2)).is_equal("This value cannot be changed here.")


func test_locked_layers_keep_their_pixels() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 8, 5), 1)
	layer.locked = true
	session.attributes.show_view(&"cell_colors")
	assert_str(session.set_attribute(Vector2i(1, 1), 0, 2)).is_equal("Some pixels are on locked or text layers and were left.")
	assert_int(_index(layer, 3, 3)).is_equal(1)


# Interface ---------------------------------------------------------------------------

func test_the_view_menu_shows_and_chooses_views() -> void:
	var screen: MainScreen = _screen()
	var view_menu: PopupMenu = screen.find_child("View", true, false) as PopupMenu
	var kinds: PopupMenu = screen.find_child("AttributeViews", true, false) as PopupMenu
	var toggle: int = view_menu.get_item_index(MainScreen.ViewItem.ATTRIBUTES)
	var choose: int = view_menu.get_item_index(MainScreen.ViewItem.ATTRIBUTE_KINDS)
	assert_str(view_menu.get_item_text(toggle)).is_equal("Attribute View")
	assert_bool(view_menu.is_item_disabled(toggle)).is_true()
	assert_bool(view_menu.is_item_disabled(choose)).is_true()
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	assert_bool(view_menu.is_item_disabled(toggle)).is_false()
	assert_bool(view_menu.is_item_disabled(choose)).is_false()
	assert_int(kinds.item_count).is_equal(2)
	assert_str(kinds.get_item_text(1)).is_equal("Index")
	var layer: AttributeLayer = screen.canvas_area.attribute_layer
	assert_bool(layer.visible).is_false()
	screen.run_view_item(MainScreen.ViewItem.ATTRIBUTES)
	assert_str(String(session.attributes.get_view().id)).is_equal("cell_colors")
	assert_bool(layer.visible).is_true()
	assert_bool(view_menu.is_item_checked(toggle)).is_true()
	assert_bool(kinds.is_item_checked(0)).is_true()
	kinds.index_pressed.emit(1)
	assert_str(String(session.attributes.get_view().id)).is_equal("index")
	assert_bool(kinds.is_item_checked(1)).is_true()
	screen.run_view_item(MainScreen.ViewItem.ATTRIBUTES)
	assert_object(session.attributes.get_view()).is_null()
	assert_bool(layer.visible).is_false()
	# On again: the view chosen last.
	screen.run_view_item(MainScreen.ViewItem.ATTRIBUTES)
	assert_str(String(session.attributes.get_view().id)).is_equal("index")


func test_the_status_bar_says_the_values_under_the_pointer() -> void:
	var screen: MainScreen = _screen()
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(TestTarget.ID, &"cells", &"screen")).is_empty()
	_paint(session.get_active_layer(), Rect2i(0, 0, 8, 5), 1)
	var bar: StatusBar = screen.find_child("StatusBar", true, false) as StatusBar
	var label: Label = bar.find_child("Clash", true, false) as Label
	bar.show_cursor(Vector2i(2, 2), true)
	assert_str(label.text).is_empty()
	screen.choose_attributes(&"cell_colors")
	bar.show_cursor(Vector2i(2, 2), true)
	assert_str(label.text).is_equal("Colours 1, 0")
	bar.show_cursor(Vector2i(-1, -1), false)
	assert_str(label.text).is_empty()
