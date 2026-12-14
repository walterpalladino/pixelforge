extends GdUnitTestSuite
## The layers panel and the Layer menu.


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _names(panel: LayersPanel) -> Array[String]:
	var names: Array[String] = []
	for row: LayerRow in panel.get_rows():
		names.append(row.layer.name)
	return names


func _click(at: Vector2, pressed: bool = true, double: bool = false) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.double_click = double
	event.global_position = at
	return event


func _motion(at: Vector2) -> InputEventMouseMotion:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.global_position = at
	return event


func test_rows_list_layers_top_first() -> void:
	var screen: MainScreen = _screen()
	var panel: LayersPanel = screen.layers_panel
	panel.get_button(&"new").pressed.emit()
	panel.get_button(&"new").pressed.emit()
	assert_array(_names(panel)).is_equal(["Layer 3", "Layer 2", "Background"])
	screen.session.undo()
	assert_array(_names(panel)).is_equal(["Layer 2", "Background"])
	assert_str((panel.find_child("Count", true, false) as Label).text).is_equal("2 / 32")


func test_clicking_a_row_selects_its_layer() -> void:
	var screen: MainScreen = _screen()
	var panel: LayersPanel = screen.layers_panel
	screen.session.add_layer()
	var bottom: LayerRow = panel.get_rows()[1]
	panel.handle_row_input(bottom, _click(Vector2.ZERO))
	panel.handle_row_input(bottom, _click(Vector2.ZERO, false))
	assert_object(screen.session.get_active_layer()).is_same(bottom.layer)
	assert_bool(panel.get_button(&"merge").disabled).is_true()
	assert_bool(panel.get_button(&"down").disabled).is_true()
	assert_bool(panel.get_button(&"up").disabled).is_false()


func test_dragging_a_row_moves_its_layer() -> void:
	var screen: MainScreen = _screen()
	var panel: LayersPanel = screen.layers_panel
	screen.session.add_layer()
	screen.session.add_layer()
	await get_tree().process_frame
	var rows: Array[LayerRow] = panel.get_rows()
	var top: Rect2 = rows[0].get_global_rect()
	var bottom: Rect2 = rows[2].get_global_rect()
	assert_float(bottom.position.y).is_greater(top.position.y)
	panel.handle_row_input(rows[0], _click(top.get_center()))
	panel.handle_row_input(rows[0], _motion(top.get_center() + Vector2(0, 2)))
	panel.handle_row_input(rows[0], _motion(bottom.get_center()))
	panel.handle_row_input(rows[0], _click(bottom.get_center(), false))
	assert_array(_names(panel)).is_equal(["Layer 2", "Background", "Layer 3"])
	assert_str(screen.session.undo_stack.undo_label()).is_equal("Move Layer")
	# A small wobble is a click, not a drag.
	rows = panel.get_rows()
	panel.handle_row_input(rows[0], _click(top.get_center()))
	panel.handle_row_input(rows[0], _motion(top.get_center() + Vector2(0, 3)))
	panel.handle_row_input(rows[0], _click(top.get_center(), false))
	assert_array(_names(panel)).is_equal(["Layer 2", "Background", "Layer 3"])


func test_switches_write_the_layer() -> void:
	var screen: MainScreen = _screen()
	var row: LayerRow = screen.layers_panel.get_rows()[0]
	row.get_button("Lock").button_pressed = true
	assert_bool(row.layer.locked).is_true()
	row.get_button("AlphaLock").button_pressed = true
	assert_bool(row.layer.alpha_lock).is_true()
	row.get_button("Cycling").button_pressed = false
	assert_bool(row.layer.cycling_enabled).is_false()
	row.get_button("Eye").pressed.emit()
	assert_bool(row.layer.visible).is_false()
	assert_bool(row.get_button("Eye").button_pressed).is_false()
	# Changes made elsewhere show in the row.
	row.layer.locked = false
	assert_bool(row.get_button("Lock").button_pressed).is_false()


func test_alt_click_on_visibility_solos() -> void:
	var screen: MainScreen = _screen()
	screen.session.add_layer()
	var rows: Array[LayerRow] = screen.layers_panel.get_rows()
	var eye: Button = rows[0].get_button("Eye")
	var alt_click: InputEventMouseButton = _click(Vector2.ZERO)
	alt_click.alt_pressed = true
	eye.gui_input.emit(alt_click)
	eye.pressed.emit()
	assert_bool(rows[0].layer.visible).is_true()
	assert_bool(rows[1].layer.visible).is_false()


func test_double_click_renames() -> void:
	var screen: MainScreen = _screen()
	var panel: LayersPanel = screen.layers_panel
	var row: LayerRow = panel.get_rows()[0]
	panel.handle_row_input(row, _click(Vector2.ZERO, true, true))
	assert_bool(row.is_renaming()).is_true()
	var edit: LineEdit = row.find_child("NameEdit", true, false) as LineEdit
	edit.text_submitted.emit("Background")
	assert_bool(row.is_renaming()).is_false()
	assert_str(row.layer.name).is_equal("Background")
	assert_str((row.find_child("Name", true, false) as Label).text).is_equal("Background")


func test_full_document_disables_adding() -> void:
	var screen: MainScreen = _screen()
	var panel: LayersPanel = screen.layers_panel
	for count: int in 31:
		screen.session.add_layer()
	assert_bool(panel.get_button(&"new").disabled).is_true()
	assert_bool(panel.get_button(&"duplicate").disabled).is_true()
	assert_str(panel.get_button(&"new").tooltip_text).is_equal(EditorSession.PROBLEM_FULL)
	assert_str((panel.find_child("Count", true, false) as Label).text).is_equal("32 / 32")
	screen.session.delete_layer()
	assert_bool(panel.get_button(&"new").disabled).is_false()


func test_refusals_are_reported() -> void:
	var screen: MainScreen = _screen()
	var reported: Array[String] = []
	screen.layers_panel.problem.connect(func(text: String) -> void: reported.append(text))
	screen.layers_panel.get_button(&"flatten").pressed.emit()
	assert_int(reported.size()).is_equal(1)


func test_thumbnails_follow_the_pixels() -> void:
	var screen: MainScreen = _screen()
	var panel: LayersPanel = screen.layers_panel
	var row: LayerRow = panel.get_rows()[0]
	panel.refresh_thumbnails()
	var before: Image = row.get_thumbnail()
	assert_float(before.get_pixel(0, 0).a).is_equal(0.0)
	row.layer.get_image().fill(IndexImage.encode(1, IndexImage.OPAQUE))
	row.layer.mark_changed(Rect2i(0, 0, 320, 200))
	panel.refresh_thumbnails()
	assert_float(row.get_thumbnail().get_pixel(0, 0).a).is_equal(1.0)
	assert_int(row.get_thumbnail().get_width()).is_equal(LayerRow.THUMBNAIL_BOX.x)


func test_layer_menu_and_reference_files() -> void:
	var screen: MainScreen = _screen()
	screen.run_layer_item(MainScreen.LayerItem.NEW)
	screen.run_layer_item(MainScreen.LayerItem.MOVE_DOWN)
	assert_array(_names(screen.layers_panel)).is_equal(["Background", "Layer 2"])
	screen.run_layer_item(MainScreen.LayerItem.MERGE_DOWN)
	assert_int(screen.session.document.layer_count()).is_equal(2)
	var path: String = "user://reference_test.png"
	var picture: Image = Image.create_empty(10, 10, false, Image.FORMAT_RGB8)
	picture.fill(Color.GREEN)
	picture.save_png(path)
	assert_str(screen.add_reference_from(path)).is_empty()
	# New layers go above the active one, which is now the bottom layer.
	var reference: LayerRow = screen.layers_panel.get_rows()[1]
	assert_str(reference.layer.name).is_equal("reference_test")
	var opacity: HSlider = reference.find_child("Opacity", true, false) as HSlider
	assert_bool(opacity.visible).is_true()
	opacity.value = 0.25
	assert_float(reference.layer.reference_opacity).is_equal(0.25)
	assert_bool(reference.get_button("AlphaLock").disabled).is_true()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_str(screen.add_reference_from("user://missing.png")).is_not_empty()
