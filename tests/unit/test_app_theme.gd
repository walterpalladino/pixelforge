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
