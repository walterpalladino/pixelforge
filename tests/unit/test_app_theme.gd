extends GdUnitTestSuite
## The app theme (D-06, M3-L1..L5): retro by default, applied to every control the
## main screen builds, dialogs included, and the pixel icons on the buttons.


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


## Every control under `node`, windows' contents included (not engine internals).
func _controls(node: Node, found: Array[Control]) -> Array[Control]:
	for child: Node in node.get_children():
		var control: Control = child as Control
		if control != null:
			found.append(control)
		_controls(child, found)
	return found


func test_retro_is_the_default_theme() -> void:
	var screen: MainScreen = _screen()
	assert_object(screen.theme).is_same(AppTheme.named(AppTheme.DEFAULT))
	assert_str(AppTheme.DEFAULT).is_equal("Retro")
	assert_array(AppTheme.names()).contains([AppTheme.DEFAULT, AppTheme.DARK])


func test_every_built_control_takes_the_app_theme() -> void:
	var screen: MainScreen = _screen()
	var theme: Theme = AppTheme.named(AppTheme.DEFAULT)
	var button_box: StyleBox = theme.get_stylebox(&"normal", &"Button")
	var font: Font = theme.default_font
	var controls: Array[Control] = _controls(screen, [])
	# The main window, the docks and every dialog's contents.
	assert_int(controls.size()).is_greater(100)
	var stray: Array[String] = []
	for control: Control in controls:
		if control.get_theme_stylebox(&"normal", &"Button") != button_box \
				or control.get_theme_default_font() != font:
			stray.append(String(screen.get_path_to(control)))
	assert_array(stray).is_empty()


func test_dialogs_take_the_app_theme() -> void:
	var screen: MainScreen = _screen()
	var font: Font = AppTheme.named(AppTheme.DEFAULT).default_font
	var dialogs: Array[Window] = [screen.palette_editor, screen.ramp_editor, screen.from_image_dialog]
	for dialog: Window in dialogs:
		assert_object(dialog.get_theme_default_font()).is_same(font)


func test_themes_keep_text_readable() -> void:
	for theme_name: String in AppTheme.names():
		var colors: AppTheme.Colors = AppTheme.colors_of(theme_name)
		assert_float(AppTheme.contrast(colors.text, colors.background)).is_greater_equal(4.5)
		assert_float(AppTheme.contrast(colors.text, colors.menu)).is_greater_equal(4.5)


func test_the_dark_theme_differs_from_the_retro_one() -> void:
	var retro: Theme = AppTheme.named(AppTheme.DEFAULT)
	var dark: Theme = AppTheme.named(AppTheme.DARK)
	assert_object(dark).is_not_same(retro)
	assert_that(dark.get_color(&"font_color", &"Label")).is_not_equal(retro.get_color(&"font_color", &"Label"))


func test_tools_show_pixel_icons_with_named_tooltips() -> void:
	var screen: MainScreen = _screen()
	for button: Node in screen.toolbox.get_children():
		var tool_button: Button = button as Button
		assert_object(tool_button.icon).is_not_null()
		assert_str(tool_button.text).is_empty()
		assert_str(tool_button.tooltip_text).is_not_empty()
	assert_int(screen.toolbox.columns).is_equal(2)


func test_layer_buttons_and_switches_show_icons() -> void:
	var screen: MainScreen = _screen()
	for id: StringName in [&"new", &"duplicate", &"delete", &"up", &"down", &"merge", &"flatten", &"reference"]:
		var button: Button = screen.layers_panel.get_button(id)
		assert_object(button.icon).is_not_null()
		assert_str(button.tooltip_text).is_not_empty()
	var row: LayerRow = screen.layers_panel.get_rows()[0]
	for switch_name: String in ["Eye", "Lock", "AlphaLock", "Cycling"]:
		assert_object(row.get_button(switch_name).icon).is_not_null()


func test_the_active_layer_row_takes_the_theme_selected_look() -> void:
	var screen: MainScreen = _screen()
	var row: LayerRow = screen.layers_panel.get_rows()[0]
	row.set_active(true)
	var selected: StyleBox = AppTheme.named(AppTheme.DEFAULT).get_stylebox(&"selected", &"ItemList")
	assert_object(row.get_theme_stylebox(&"panel")).is_same(selected)
	row.set_active(false)
	assert_object(row.get_theme_stylebox(&"panel")).is_not_same(selected)


func test_missing_icons_are_null() -> void:
	assert_object(AppTheme.icon(&"pencil")).is_not_null()
	assert_object(AppTheme.icon(&"no_such_icon")).is_null()


func test_built_text_uses_only_glyphs_the_pixel_font_has() -> void:
	var screen: MainScreen = _screen()
	var font: Font = AppTheme.named(AppTheme.DEFAULT).default_font
	var missing: Array[String] = []
	for control: Control in _controls(screen, []):
		var texts: Array[String] = []
		var button: Button = control as Button
		var label: Label = control as Label
		if button != null:
			texts.append(button.text)
		if label != null:
			texts.append(label.text)
		var options: OptionButton = control as OptionButton
		if options != null:
			for at: int in options.item_count:
				texts.append(options.get_item_text(at))
		for text: String in texts:
			for at: int in text.length():
				if not font.has_char(text.unicode_at(at)):
					missing.append("%s: %s" % [screen.get_path_to(control), text[at]])
	assert_array(missing).is_empty()


func test_buttons_at_rest_are_raised_light_top_left_dark_bottom_right() -> void:
	# M3-L6: a lighter top and left edge than the right and bottom, in both themes;
	# pressed and hovered buttons stay flat.
	for theme_name: String in AppTheme.names():
		var made: Theme = AppTheme.named(theme_name)
		var raised: StyleBoxTexture = made.get_stylebox(&"normal", &"Button") as StyleBoxTexture
		assert_object(raised).is_not_null()
		var picture: Image = raised.texture.get_image()
		var colors: AppTheme.Colors = AppTheme.colors_of(theme_name)
		assert_int(picture.get_pixel(1, 0).to_rgba32()).is_equal(colors.light_edge().to_rgba32())
		assert_int(picture.get_pixel(0, 1).to_rgba32()).is_equal(colors.light_edge().to_rgba32())
		var last: int = picture.get_width() - 1
		assert_int(picture.get_pixel(last, 1).to_rgba32()).is_equal(colors.dark_edge().to_rgba32())
		assert_int(picture.get_pixel(1, last).to_rgba32()).is_equal(colors.dark_edge().to_rgba32())
		# The middle is flat, a pixel in from the edges included.
		for at: Vector2i in [Vector2i(1, 1), Vector2i(last / 2, last / 2), Vector2i(last - 1, last - 1)]:
			assert_int(picture.get_pixel(at.x, at.y).to_rgba32()).is_equal(colors.menu.to_rgba32())
		assert_float(colors.light_edge().get_luminance()).is_greater(colors.dark_edge().get_luminance())
		assert_float(raised.get_content_margin(SIDE_LEFT)).is_equal(5.0)
		assert_object(made.get_stylebox(&"pressed", &"Button") as StyleBoxFlat).is_not_null()
		assert_object(made.get_stylebox(&"hover", &"Button") as StyleBoxFlat).is_not_null()
		# Open menus keep a flat background.
		assert_object(made.get_stylebox(&"panel", &"PopupMenu") as StyleBoxFlat).is_not_null()


func test_the_color_pickers_mode_buttons_and_link_take_the_theme() -> void:
	# The palette editor's ColorPicker draws RGB / HSV / Linear with TabContainer's
	# tab boxes: they are the buttons' own, the chosen mode pressed. Its macOS
	# permission link is written in the theme's ink, its underline below the letters.
	for theme_name: String in AppTheme.names():
		var made: Theme = AppTheme.named(theme_name)
		assert_object(made.get_stylebox(&"tab_unselected", &"TabContainer")).is_same(made.get_stylebox(&"normal", &"Button"))
		assert_object(made.get_stylebox(&"tab_selected", &"TabContainer")).is_same(made.get_stylebox(&"pressed", &"Button"))
		assert_object(made.get_stylebox(&"tab_hovered", &"TabContainer")).is_same(made.get_stylebox(&"hover", &"Button"))
		var colors: AppTheme.Colors = AppTheme.colors_of(theme_name)
		assert_float(AppTheme.contrast(made.get_color(&"font_color", &"LinkButton"), colors.menu)).is_greater_equal(4.5)
		assert_int(made.get_constant(&"underline_spacing", &"LinkButton")).is_greater(0)


func test_every_window_draws_textures_sharp() -> void:
	# Dialogs and popups are windows of their own; smoothed, the raised boxes
	# blurred into gradients (M3-L6). Those added later too.
	var screen: MainScreen = _screen()
	var windows: Array[Node] = screen.find_children("*", "Window", true, false)
	assert_int(windows.size()).is_greater(5)
	for window: Node in windows:
		assert_int((window as Window).canvas_item_default_texture_filter) \
			.is_equal(Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	var later: AcceptDialog = AcceptDialog.new()
	screen.add_child(later)
	assert_int(later.canvas_item_default_texture_filter).is_equal(Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	later.queue_free()
