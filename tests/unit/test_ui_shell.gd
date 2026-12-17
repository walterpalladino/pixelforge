extends GdUnitTestSuite
## M6 UI shell: the 1× preview, the status bar, the Help menu, the quick actions
## under the toolbox, and the icons of dropdown choices.


func _screen() -> MainScreen:
	return auto_free(MainScreen.new())


# --- 1× preview ---


func test_pixel_shape_widens_or_heightens_pixels() -> void:
	assert_that(PreviewPanel.pixel_shape(1.0)).is_equal(Vector2.ONE)
	assert_that(PreviewPanel.pixel_shape(1.2)).is_equal(Vector2(1.2, 1.0))
	assert_that(PreviewPanel.pixel_shape(0.5)).is_equal(Vector2(1.0, 2.0))


func test_divisor_is_the_smallest_that_fits() -> void:
	assert_int(PreviewPanel.divisor_for(Vector2(100, 50), Vector2(100, 120))).is_equal(1)
	assert_int(PreviewPanel.divisor_for(Vector2(101, 50), Vector2(100, 120))).is_equal(2)
	assert_int(PreviewPanel.divisor_for(Vector2(320, 200), Vector2(100, 120))).is_equal(4)
	assert_int(PreviewPanel.divisor_for(Vector2(50, 500), Vector2(100, 120))).is_equal(5)
	assert_int(PreviewPanel.divisor_for(Vector2(50, 50), Vector2.ZERO)).is_equal(1)


func test_preview_shows_one_to_one_with_true_pixel_shape() -> void:
	var panel: PreviewPanel = auto_free(PreviewPanel.new())
	panel.size = Vector2(200, 300)
	var document: Document = Document.create(Vector2i(40, 30))
	document.pixel_aspect = 1.2
	panel.set_document(document)
	assert_int(panel.get_divisor()).is_equal(1)
	assert_vector(panel.shown_size()).is_equal_approx(Vector2(48, 30), Vector2(0.01, 0.01))
	assert_str((panel.find_child("Scale", true, false) as Label).text).is_equal("1×")


func test_preview_shrinks_by_whole_steps_when_too_big() -> void:
	var panel: PreviewPanel = auto_free(PreviewPanel.new())
	panel.size = Vector2(100, 300)
	var document: Document = Document.create(Vector2i(320, 200))
	panel.set_document(document)
	assert_int(panel.get_divisor()).is_equal(4)
	assert_vector(panel.shown_size()).is_equal_approx(Vector2(80, 50), Vector2(0.01, 0.01))
	assert_str((panel.find_child("Scale", true, false) as Label).text).is_equal("1/4×")
	# Fits again after the canvas shrinks.
	var small: Array[Image] = [IndexImage.create(Vector2i(60, 40))]
	assert_bool(document.set_canvas(Vector2i(60, 40), small)).is_true()
	assert_int(panel.get_divisor()).is_equal(1)


func test_main_screen_shows_the_preview_and_view_hides_it() -> void:
	var screen: MainScreen = _screen()
	var preview: PreviewPanel = screen.find_child("Preview", true, false) as PreviewPanel
	assert_object(preview).is_not_null()
	assert_object(preview.get_view().document).is_same(screen.session.document)
	assert_bool(preview.visible).is_true()
	screen.run_view_item(MainScreen.ViewItem.PREVIEW)
	assert_bool(preview.visible).is_false()
	var menu: PopupMenu = screen.find_child("View", true, false) as PopupMenu
	assert_bool(menu.is_item_checked(menu.get_item_index(MainScreen.ViewItem.PREVIEW))).is_false()
	screen.run_view_item(MainScreen.ViewItem.PREVIEW)
	assert_bool(preview.visible).is_true()


# --- Status bar ---


func _label(screen: MainScreen, label_name: String) -> Label:
	return screen.find_child("StatusBar", true, false).find_child(label_name, true, false) as Label


func test_status_bar_shows_pixel_index_and_colour() -> void:
	var screen: MainScreen = _screen()
	var document: Document = screen.session.document
	document.get_palette().set_color(5, Color8(10, 20, 30))
	document.get_layer(0).set_pixel(3, 4, 5)
	screen.canvas_area.cursor_moved.emit(Vector2i(3, 4), true)
	assert_str(_label(screen, "Cursor").text).is_equal("3, 4")
	assert_str(_label(screen, "Index").text).is_equal("Index 5")
	assert_str(_label(screen, "Color").text).is_equal("10 20 30")
	var swatch: ColorRect = screen.find_child("Swatch", true, false) as ColorRect
	assert_bool(swatch.visible).is_true()
	assert_that(swatch.color).is_equal(Color8(10, 20, 30))
	# A palette edit shows at once.
	document.get_palette().set_color(5, Color8(200, 100, 0))
	assert_str(_label(screen, "Color").text).is_equal("200 100 0")
	# Off the picture: nothing.
	screen.canvas_area.cursor_moved.emit(Vector2i(-2, 4), false)
	assert_str(_label(screen, "Cursor").text).is_empty()
	assert_str(_label(screen, "Index").text).is_empty()
	assert_bool(swatch.visible).is_false()


func test_status_bar_keeps_its_height() -> void:
	var screen: MainScreen = _screen()
	add_child(screen)
	var bar: Control = screen.find_child("StatusBar", true, false) as Control
	# Over a painted pixel the colour swatch shows; off the picture it does not.
	screen.session.document.get_layer(0).set_pixel(3, 4, 5)
	screen.canvas_area.cursor_moved.emit(Vector2i(3, 4), true)
	assert_bool((bar.find_child("Swatch", true, false) as Control).visible).is_true()
	var over: float = bar.get_combined_minimum_size().y
	assert_float(over).is_greater_equal(StatusBar.SWATCH.y)
	screen.canvas_area.cursor_moved.emit(Vector2i(-2, 4), false)
	assert_float(bar.get_combined_minimum_size().y).is_equal(over)
	# In either font.
	AppSettings.pixel_font = false
	screen.apply_settings()
	over = bar.get_combined_minimum_size().y
	screen.canvas_area.cursor_moved.emit(Vector2i(3, 4), true)
	assert_float(bar.get_combined_minimum_size().y).is_equal(over)
	AppSettings.reset()


func test_status_bar_keeps_clear_of_rounded_window_corners() -> void:
	var screen: MainScreen = _screen()
	add_child(screen)
	var bar: Control = screen.find_child("StatusBar", true, false) as Control
	var row: Control = bar.find_child("Row", true, false) as Control
	var margin: MarginContainer = row.get_parent() as MarginContainer
	var extra: Vector2 = bar.get_combined_minimum_size() - row.get_combined_minimum_size()
	# Clear of the corners at both sides, and more room under the text than over it.
	assert_float(extra.x).is_greater_equal(2.0 * StatusBar.SIDE_MARGIN)
	assert_int(margin.get_theme_constant(&"margin_left")).is_equal(StatusBar.SIDE_MARGIN)
	assert_int(margin.get_theme_constant(&"margin_right")).is_equal(StatusBar.SIDE_MARGIN)
	assert_int(margin.get_theme_constant(&"margin_bottom")).is_greater(margin.get_theme_constant(&"margin_top"))


func test_status_bar_shows_zoom_and_selection_size() -> void:
	var screen: MainScreen = _screen()
	screen.canvas_area.zoom_changed.emit(3)
	assert_str(_label(screen, "Zoom").text).is_equal("3×")
	assert_str(_label(screen, "Selection").text).is_empty()
	var mask: SelectionMask = SelectionMask.new(screen.session.document.size)
	mask.select_rect(Rect2i(10, 20, 16, 9))
	screen.session.set_selection(mask, "Select")
	assert_str(_label(screen, "Selection").text).is_equal("Selection 16×9")
	screen.session.select_all()
	var size: Vector2i = screen.session.document.size
	assert_str(_label(screen, "Selection").text).is_equal("Selection %d×%d" % [size.x, size.y])


# --- Help ---


func test_help_menu_has_about() -> void:
	var screen: MainScreen = _screen()
	var menu: PopupMenu = screen.find_child("Help", true, false) as PopupMenu
	assert_object(menu).is_not_null()
	assert_str(menu.get_item_text(menu.get_item_index(MainScreen.HelpItem.ABOUT))).is_equal("About PixelForge…")
	var text: String = MainScreen.about_text()
	assert_str(text).contains("PixelForge")
	assert_str(text).contains("Godot")
	assert_str((screen.find_child("About", true, false) as AcceptDialog).dialog_text).is_equal(text)


# --- Quick actions ---


func _quick(screen: MainScreen, button_name: String) -> Button:
	return screen.find_child("QuickActions", true, false).get_node(button_name) as Button


func test_quick_actions_follow_the_undo_stack() -> void:
	var screen: MainScreen = _screen()
	var undo: Button = _quick(screen, "Undo")
	var redo: Button = _quick(screen, "Redo")
	assert_object(undo.icon).is_not_null()
	assert_bool(undo.disabled).is_true()
	assert_bool(redo.disabled).is_true()
	screen.run_image_item(MainScreen.ImageItem.FLIP_VERTICAL)
	assert_bool(undo.disabled).is_false()
	undo.pressed.emit()
	assert_int(screen.session.undo_stack.undo_count()).is_equal(0)
	assert_bool(undo.disabled).is_true()
	assert_bool(redo.disabled).is_false()
	redo.pressed.emit()
	assert_int(screen.session.undo_stack.undo_count()).is_equal(1)
	assert_bool(redo.disabled).is_true()


func test_quick_actions_follow_a_new_document() -> void:
	var screen: MainScreen = _screen()
	screen.run_image_item(MainScreen.ImageItem.FLIP_VERTICAL)
	screen.session.new_document(Vector2i(32, 32))
	assert_bool(_quick(screen, "Undo").disabled).is_true()
	screen.run_image_item(MainScreen.ImageItem.FLIP_VERTICAL)
	assert_bool(_quick(screen, "Undo").disabled).is_false()


func test_tile_button_and_menu_agree() -> void:
	var screen: MainScreen = _screen()
	var tile: Button = _quick(screen, "Tile")
	assert_bool(tile.toggle_mode).is_true()
	tile.button_pressed = true
	tile.pressed.emit()
	assert_bool(screen.session.tile_mode).is_true()
	assert_bool(screen.canvas_area.tile_mode).is_true()
	screen.run_view_item(MainScreen.ViewItem.TILE_MODE)
	assert_bool(screen.session.tile_mode).is_false()
	assert_bool(tile.button_pressed).is_false()


func test_undo_tooltip_names_the_shortcut() -> void:
	var screen: MainScreen = _screen()
	var undo: String = Actions.key_text(Actions.for_platform(KEY_MASK_CMD_OR_CTRL | KEY_Z))
	var redo: String = Actions.key_text(Actions.for_platform(KEY_MASK_CMD_OR_CTRL | KEY_MASK_SHIFT | KEY_Z))
	assert_str(_quick(screen, "Undo").tooltip_text).is_equal("Undo (%s)" % undo)
	assert_str(_quick(screen, "Redo").tooltip_text).is_equal("Redo (%s)" % redo)


# --- Icons ---


func test_every_choice_icon_exists() -> void:
	var screen: MainScreen = _screen()
	var with_icons: int = 0
	for tool: Tool in screen.session.tools.get_tools():
		for option: ToolOption in tool.get_options():
			if option.kind != ToolOption.Kind.CHOICE or option.icons.is_empty():
				continue
			with_icons += 1
			assert_int(option.icons.size()).is_equal(option.choices.size())
			for id: String in option.icons:
				assert_object(AppTheme.icon(StringName(id))).override_failure_message(id).is_not_null()
	# Shapes on pencil, line and eraser; regions on fill and select.
	assert_int(with_icons).is_greater_equal(5)
	for ids: PackedStringArray in [CycleRangePanel.DIRECTION_ICONS, CycleRangePanel.MODE_ICONS]:
		for id: String in ids:
			assert_object(AppTheme.icon(StringName(id))).override_failure_message(id).is_not_null()
	for id: StringName in [&"range_add", &"warning", &"undo", &"redo", &"tile", &"centre_axis"]:
		assert_object(AppTheme.icon(id)).override_failure_message(id).is_not_null()


func test_tool_options_show_choice_icons() -> void:
	var screen: MainScreen = _screen()
	var panel: ToolOptionsPanel = screen.tool_options
	for tool_id: StringName in [&"pencil", &"fill"]:
		screen.session.tools.select(tool_id)
		await get_tree().process_frame
		var options: Array[ToolOption] = screen.session.tools.active_tool.get_options()
		var controls: Array[Control] = panel.get_option_controls()
		var shown: int = 0
		for at: int in options.size():
			if options[at].icons.is_empty():
				continue
			var button: OptionButton = controls[at] as OptionButton
			for item: int in button.item_count:
				assert_object(button.get_item_icon(item)).is_not_null()
			shown += 1
		assert_int(shown).override_failure_message(tool_id).is_equal(1)
