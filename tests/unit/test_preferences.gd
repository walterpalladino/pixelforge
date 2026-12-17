extends GdUnitTestSuite
## Preferences (M6-07, M6-08): AppSettings and Edit > Preferences (groups on the
## left, settings on the right): theme, pixel font, UI scale, grid colours, cell
## grid size, undo memory, autosave interval and the trackpad scroll speed. The
## Shortcuts page: test_actions.gd.

var _folder: String = ""
var _window_scale: float = 1.0


func before_test() -> void:
	_folder = create_temp_dir("preferences")
	AppSettings.folder = _folder
	DirAccess.remove_absolute(AppSettings.settings_file())
	AppSettings.reset()
	_window_scale = get_tree().root.content_scale_factor


func after_test() -> void:
	AppSettings.folder = "user://"
	AppSettings.reset()
	get_tree().root.content_scale_factor = _window_scale


func _write(text: String) -> void:
	var file: FileAccess = FileAccess.open(AppSettings.settings_file(), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _dialog(screen: MainScreen) -> PreferencesDialog:
	return screen.find_child("Preferences", true, false) as PreferencesDialog


func _open(screen: MainScreen) -> PreferencesDialog:
	screen.run_edit_item(MainScreen.EditItem.PREFERENCES)
	return _dialog(screen)


func _pan(screen: MainScreen, delta: Vector2) -> Vector2:
	var area: CanvasArea = screen.canvas_area
	var before: Vector2 = area.layout.offset
	var gesture: InputEventPanGesture = InputEventPanGesture.new()
	gesture.delta = delta
	area._gui_input(gesture)
	return area.layout.offset - before


# AppSettings ------------------------------------------------------------------------

func test_settings_are_kept_between_sessions() -> void:
	AppSettings.pan_speed = 0.35
	AppSettings.pixel_grid_color = Color8(10, 20, 30, 40)
	AppSettings.cell_size = Vector2i(4, 8)
	AppSettings.cell_color = Color8(200, 100, 50, 128)
	AppSettings.ui_scale = 1.5
	AppSettings.theme = AppTheme.DARK
	AppSettings.pixel_font = false
	AppSettings.undo_budget_mb = 64
	AppSettings.autosave_minutes = 0
	assert_str(AppSettings.save_file()).is_empty()
	AppSettings.reset()
	assert_that(AppSettings.cell_size).is_equal(GridOverlay.DEFAULT_CELL_SIZE)
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal_approx(0.35, 0.000001)
	assert_that(AppSettings.pixel_grid_color).is_equal(Color8(10, 20, 30, 40))
	assert_that(AppSettings.cell_size).is_equal(Vector2i(4, 8))
	assert_that(AppSettings.cell_color).is_equal(Color8(200, 100, 50, 128))
	assert_float(AppSettings.ui_scale).is_equal(1.5)
	assert_str(AppSettings.theme).is_equal(AppTheme.DARK)
	assert_bool(AppSettings.pixel_font).is_false()
	assert_int(AppSettings.undo_budget_mb).is_equal(64)
	assert_int(AppSettings.autosave_minutes).is_equal(0)


func test_missing_or_bad_settings_give_the_defaults() -> void:
	AppSettings.pan_speed = 2.0
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	for text: String in ["not json", "{\"pan_speed\": 99}", "{\"pan_speed\": \"fast\"}", "[1, 2]",
			"{\"cell_size\": [0, 8]}", "{\"cell_size\": [4.5, 8]}", "{\"cell_size\": [4]}", "{\"cell_size\": [999, 8]}",
			"{\"cell_color\": \"red\"}", "{\"cell_color\": 12}", "{\"pixel_grid_color\": \"zz112233\"}"]:
		_write(text)
		AppSettings.pan_speed = 2.0
		AppSettings.cell_size = Vector2i(3, 3)
		AppSettings.cell_color = Color.RED
		AppSettings.pixel_grid_color = Color.RED
		AppSettings.load_file()
		assert_float(AppSettings.pan_speed).override_failure_message(text).is_equal(1.0)
		assert_that(AppSettings.cell_size).override_failure_message(text).is_equal(GridOverlay.DEFAULT_CELL_SIZE)
		assert_that(AppSettings.cell_color).override_failure_message(text).is_equal(GridOverlay.DEFAULT_CELL_COLOR)
		assert_that(AppSettings.pixel_grid_color).override_failure_message(text) \
			.is_equal(GridOverlay.DEFAULT_PIXEL_COLOR)


func test_bad_interface_and_editing_values_give_the_defaults() -> void:
	for text: String in ["{\"ui_scale\": 0.5}", "{\"ui_scale\": 3}", "{\"theme\": \"Neon\"}", "{\"theme\": 1}",
			"{\"pixel_font\": \"yes\"}", "{\"undo_budget_mb\": 1}", "{\"undo_budget_mb\": 64.5}",
			"{\"autosave_minutes\": -1}", "{\"autosave_minutes\": 61}"]:
		_write(text)
		AppSettings.load_file()
		assert_float(AppSettings.ui_scale).override_failure_message(text).is_equal(AppSettings.UI_SCALE_AUTOMATIC)
		assert_str(AppSettings.theme).override_failure_message(text).is_equal(AppTheme.DEFAULT)
		assert_bool(AppSettings.pixel_font).override_failure_message(text).is_true()
		assert_int(AppSettings.undo_budget_mb).override_failure_message(text).is_equal(256)
		assert_int(AppSettings.autosave_minutes).override_failure_message(text).is_equal(2)


func test_one_bad_value_spoils_only_itself() -> void:
	_write("{\"pan_speed\": \"fast\", \"cell_size\": [16, 16], \"cell_color\": \"ff000080\"}")
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	assert_that(AppSettings.cell_size).is_equal(Vector2i(16, 16))
	assert_that(AppSettings.cell_color).is_equal(Color.html("ff000080"))


# The window --------------------------------------------------------------------------

func test_groups_on_the_left_settings_on_the_right() -> void:
	var screen: MainScreen = _screen()
	var dialog: PreferencesDialog = _open(screen)
	assert_bool(dialog.visible).is_true()
	var groups: ItemList = dialog.find_child("Groups", true, false) as ItemList
	var names: Array[String] = []
	for at: int in groups.item_count:
		names.append(groups.get_item_text(at))
	assert_array(names).is_equal(["Interface", "Canvas", "Editing", "Input", "Shortcuts"])
	assert_str(dialog.get_page()).is_equal("Interface")
	assert_bool((dialog.find_child("Theme", true, false) as Control).is_visible_in_tree()).is_true()
	groups.item_selected.emit(1)
	assert_str(dialog.get_page()).is_equal("Canvas")
	assert_bool((dialog.find_child("CellSize", true, false) as Control).is_visible_in_tree()).is_true()
	assert_bool((dialog.find_child("PanSpeed", true, false) as Control).is_visible_in_tree()).is_false()
	groups.item_selected.emit(3)
	assert_str(dialog.get_page()).is_equal("Input")
	assert_bool((dialog.find_child("PanSpeed", true, false) as Control).is_visible_in_tree()).is_true()
	assert_bool((dialog.find_child("CellSize", true, false) as Control).is_visible_in_tree()).is_false()


func test_the_window_fits_the_smallest_window_at_the_largest_scale() -> void:
	var room: Vector2 = Vector2(MainScreen.MIN_WINDOW_SIZE) / MainScreen.MAX_UI_SCALE
	var screen: MainScreen = _screen()
	var dialog: PreferencesDialog = _open(screen)
	# In either font.
	for pixel_font: bool in [true, false]:
		dialog.set_pixel_font(pixel_font)
		for page: int in PreferencesDialog.PAGES.size():
			dialog.show_page(page)
			dialog.reset_size()
			assert_bool(dialog.size.x <= room.x and dialog.size.y <= room.y) \
				.override_failure_message("%s, pixel font %s: %v in %v" % [PreferencesDialog.PAGES[page], pixel_font,
					dialog.size, room]).is_true()


func test_cell_grid_settings_moved_from_the_view_menu() -> void:
	var screen: MainScreen = _screen()
	var grid: GridOverlay = screen.canvas_area.grid
	var dialog: PreferencesDialog = _open(screen)
	var choice: OptionButton = dialog.find_child("CellSize", true, false) as OptionButton
	assert_str(choice.get_item_text(choice.selected)).is_equal("8×8")
	# The grid is hidden, and the page says how to show it.
	assert_bool((dialog.find_child("CellHidden", true, false) as Control).visible).is_true()
	choice.item_selected.emit(1)
	assert_that(grid.cell_size).is_equal(Vector2i(4, 8))
	(dialog.find_child("CellWidth", true, false) as SpinBox).value = 12
	assert_that(grid.cell_size).is_equal(Vector2i(12, 8))
	assert_str(choice.get_item_text(choice.selected)).is_equal("Custom")
	dialog.set_cell_color(Color(0.0, 1.0, 0.0, 0.5))
	dialog.set_pixel_grid_color(Color(1.0, 0.0, 1.0, 0.25))
	assert_that(grid.cell_color).is_equal(Color(0.0, 1.0, 0.0, 0.5))
	assert_that(grid.pixel_color).is_equal(Color(1.0, 0.0, 1.0, 0.25))
	dialog.get_ok_button().pressed.emit()
	AppSettings.reset()
	AppSettings.load_file()
	assert_that(AppSettings.cell_size).is_equal(Vector2i(12, 8))
	screen.run_view_item(MainScreen.ViewItem.CELL_GRID)
	_open(screen)
	assert_bool((dialog.find_child("CellHidden", true, false) as Control).visible).is_false()


func test_cancel_puts_every_setting_back() -> void:
	var screen: MainScreen = _screen()
	var grid: GridOverlay = screen.canvas_area.grid
	var dialog: PreferencesDialog = _open(screen)
	dialog.set_cell_size(Vector2i(16, 16))
	dialog.set_cell_color(Color.RED)
	dialog.set_pixel_grid_color(Color.BLUE)
	dialog.set_pan_speed(0.5)
	assert_that(_pan(screen, Vector2(2.0, 0.0))).is_equal(Vector2(-8.0, 0.0))
	assert_bool(FileAccess.file_exists(AppSettings.settings_file())).is_false()
	dialog.get_cancel_button().pressed.emit()
	assert_that(grid.cell_size).is_equal(GridOverlay.DEFAULT_CELL_SIZE)
	assert_that(grid.cell_color).is_equal(GridOverlay.DEFAULT_CELL_COLOR)
	assert_that(grid.pixel_color).is_equal(GridOverlay.DEFAULT_PIXEL_COLOR)
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	assert_that(_pan(screen, Vector2(2.0, 0.0))).is_equal(Vector2(-16.0, 0.0))
	assert_bool(FileAccess.file_exists(AppSettings.settings_file())).is_false()


func test_trackpad_scroll_speed() -> void:
	var screen: MainScreen = _screen()
	var standard: Vector2 = _pan(screen, Vector2(0.0, 2.0))
	assert_that(standard).is_equal(Vector2(0.0, -2.0 * CanvasArea.PAN_GESTURE_SPEED))
	var dialog: PreferencesDialog = _open(screen)
	dialog.show_page(PreferencesDialog.PAGES.find("Input"))
	assert_str((dialog.find_child("PanSpeedText", true, false) as Label).text).is_equal("100 %")
	dialog.set_pan_speed(0.25)
	assert_str((dialog.find_child("PanSpeedText", true, false) as Label).text).is_equal("25 %")
	assert_that(_pan(screen, Vector2(0.0, 2.0))).is_equal(standard * 0.25)
	dialog.get_ok_button().pressed.emit()
	AppSettings.reset()
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal(0.25)


func test_the_app_puts_saved_settings_into_effect() -> void:
	AppSettings.cell_size = Vector2i(16, 16)
	AppSettings.cell_color = Color.YELLOW
	var screen: MainScreen = _screen()
	screen.apply_settings()
	assert_that(screen.canvas_area.grid.cell_size).is_equal(Vector2i(16, 16))
	assert_that(screen.canvas_area.grid.cell_color).is_equal(Color.YELLOW)


func test_tests_never_read_the_users_settings() -> void:
	AppSettings.pan_speed = 0.2
	AppSettings.save_file()
	AppSettings.reset()
	var screen: MainScreen = _screen()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	assert_that(_pan(screen, Vector2(1.0, 0.0))).is_equal(Vector2(-8.0, 0.0))


# Interface and editing (M6-07, M6-08) --------------------------------------------------

func test_the_dark_theme_shows_at_once_and_cancel_brings_back_retro() -> void:
	var screen: MainScreen = _screen()
	var dialog: PreferencesDialog = _open(screen)
	var dark: Theme = AppTheme.named(AppTheme.DARK)
	dialog.set_theme_name(AppTheme.DARK)
	assert_object(screen.theme).is_same(dark)
	# Every control and dialog takes it, the canvas surround too.
	var area: CanvasArea = screen.canvas_area
	assert_that(area.get_theme_color(&"surround", &"CanvasArea")).is_equal(AppTheme.colors_of(AppTheme.DARK).surround)
	assert_object(screen.palette_editor.get_theme_stylebox(&"panel", &"PanelContainer")) \
		.is_same(dark.get_stylebox(&"panel", &"PanelContainer"))
	assert_object(dialog.get_theme_stylebox(&"normal", &"Button")).is_same(dark.get_stylebox(&"normal", &"Button"))
	dialog.get_cancel_button().pressed.emit()
	assert_object(screen.theme).is_same(AppTheme.named(AppTheme.DEFAULT))
	_open(screen)
	dialog.set_theme_name(AppTheme.DARK)
	dialog.get_ok_button().pressed.emit()
	AppSettings.reset()
	AppSettings.load_file()
	assert_str(AppSettings.theme).is_equal(AppTheme.DARK)


func test_the_main_window_fits_the_smallest_window_at_the_largest_scale_in_either_font() -> void:
	var room: Vector2 = Vector2(MainScreen.MIN_WINDOW_SIZE) / MainScreen.MAX_UI_SCALE
	var screen: MainScreen = _screen()
	for pixel_font: bool in [true, false]:
		AppSettings.pixel_font = pixel_font
		screen.apply_settings()
		var needed: Vector2 = (screen.get_child(0) as Control).get_combined_minimum_size()
		assert_bool(needed.x <= room.x and needed.y <= room.y) \
			.override_failure_message("pixel font %s: %v in %v" % [pixel_font, needed, room]).is_true()


func test_the_pixel_font_can_be_turned_off() -> void:
	var screen: MainScreen = _screen()
	var pixel: Font = AppTheme.named(AppTheme.DEFAULT).default_font
	var dialog: PreferencesDialog = _open(screen)
	dialog.set_pixel_font(false)
	assert_object(screen.theme.default_font).is_not_same(pixel)
	assert_int(screen.theme.default_font_size).is_equal(AppTheme.PLAIN_FONT_SIZE)
	assert_object(screen.toolbox.get_theme_default_font()).is_same(ThemeDB.fallback_font)
	# The colours stay those of the theme.
	assert_that(screen.theme.get_color(&"font_color", &"Label")) \
		.is_equal(AppTheme.named(AppTheme.DEFAULT).get_color(&"font_color", &"Label"))
	dialog.set_theme_name(AppTheme.DARK)
	assert_object(screen.theme).is_same(AppTheme.named(AppTheme.DARK, false))
	dialog.get_cancel_button().pressed.emit()
	assert_object(screen.theme.default_font).is_same(pixel)


func test_ui_scale() -> void:
	var screen: MainScreen = _screen()
	var window: Window = screen.get_window()
	var automatic: float = MainScreen.ui_scale_for(DisplayServer.screen_get_scale(window.current_screen))
	assert_float(window.content_scale_factor).is_equal(automatic)
	assert_float(MainScreen.ui_scale_setting(AppSettings.UI_SCALE_AUTOMATIC, 2.0)).is_equal(2.0)
	assert_float(MainScreen.ui_scale_setting(1.25, 2.0)).is_equal(1.25)
	var dialog: PreferencesDialog = _open(screen)
	var choice: OptionButton = dialog.find_child("UiScale", true, false) as OptionButton
	assert_str(choice.get_item_text(choice.selected)).is_equal("Automatic")
	assert_array(range(choice.item_count).map(func(at: int) -> String: return choice.get_item_text(at))) \
		.is_equal(["Automatic", "100 %", "125 %", "150 %", "175 %", "200 %"])
	var blurry: Label = dialog.find_child("Blurry", true, false) as Label
	assert_bool(blurry.visible).is_false()
	dialog.set_ui_scale(1.5)
	assert_float(window.content_scale_factor).is_equal(1.5)
	# Between whole scales the pixel font is not sharp, and the page says so.
	assert_bool(blurry.visible).is_true()
	dialog.set_pixel_font(false)
	assert_bool(blurry.visible).is_false()
	dialog.set_ui_scale(2.0)
	assert_float(window.content_scale_factor).is_equal(2.0)
	dialog.get_cancel_button().pressed.emit()
	assert_float(window.content_scale_factor).is_equal(automatic)


func test_undo_memory_applies_to_every_document() -> void:
	var screen: MainScreen = _screen()
	assert_int(screen.session.undo_stack.budget).is_equal(UndoStack.DEFAULT_BUDGET)
	var dialog: PreferencesDialog = _open(screen)
	dialog.show_page(PreferencesDialog.PAGES.find("Editing"))
	dialog.set_undo_budget_mb(64)
	assert_int(screen.session.undo_stack.budget).is_equal(64 * AppSettings.MEGABYTE)
	dialog.get_ok_button().pressed.emit()
	screen.session.new_document(Vector2i(16, 16))
	assert_int(screen.session.undo_stack.budget).is_equal(64 * AppSettings.MEGABYTE)
	AppSettings.reset()
	AppSettings.load_file()
	assert_int(AppSettings.undo_budget_mb).is_equal(64)


func test_autosave_interval() -> void:
	var screen: MainScreen = _screen()
	var dialog: PreferencesDialog = _open(screen)
	var autosave: SpinBox = dialog.find_child("Autosave", true, false) as SpinBox
	assert_float(autosave.value).is_equal(2.0)
	assert_float(autosave.min_value).is_equal(0.0)
	dialog.set_autosave_minutes(0)
	dialog.get_ok_button().pressed.emit()
	AppSettings.reset()
	AppSettings.load_file()
	assert_int(AppSettings.autosave_minutes).is_equal(0)
