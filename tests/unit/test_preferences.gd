extends GdUnitTestSuite
## Preferences: AppSettings and Edit > Preferences (groups on the left, settings
## on the right): grid colours, cell grid size and the trackpad scroll speed.

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("preferences")
	AppSettings.folder = _folder
	DirAccess.remove_absolute(AppSettings.settings_file())
	AppSettings.reset()


func after_test() -> void:
	AppSettings.folder = "user://"
	AppSettings.reset()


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
	assert_str(AppSettings.save_file()).is_empty()
	AppSettings.reset()
	assert_that(AppSettings.cell_size).is_equal(GridOverlay.DEFAULT_CELL_SIZE)
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal_approx(0.35, 0.000001)
	assert_that(AppSettings.pixel_grid_color).is_equal(Color8(10, 20, 30, 40))
	assert_that(AppSettings.cell_size).is_equal(Vector2i(4, 8))
	assert_that(AppSettings.cell_color).is_equal(Color8(200, 100, 50, 128))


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
	assert_array(names).is_equal(PreferencesDialog.PAGES)
	assert_str(dialog.get_page()).is_equal("Canvas")
	assert_bool((dialog.find_child("CellSize", true, false) as Control).is_visible_in_tree()).is_true()
	assert_bool((dialog.find_child("PanSpeed", true, false) as Control).is_visible_in_tree()).is_false()
	groups.item_selected.emit(1)
	assert_str(dialog.get_page()).is_equal("Input")
	assert_bool((dialog.find_child("PanSpeed", true, false) as Control).is_visible_in_tree()).is_true()
	assert_bool((dialog.find_child("CellSize", true, false) as Control).is_visible_in_tree()).is_false()


func test_the_window_fits_the_smallest_window_at_the_largest_scale() -> void:
	var room: Vector2 = Vector2(MainScreen.MIN_WINDOW_SIZE) / MainScreen.MAX_UI_SCALE
	var screen: MainScreen = _screen()
	var dialog: PreferencesDialog = _open(screen)
	for page: int in PreferencesDialog.PAGES.size():
		dialog.show_page(page)
		dialog.reset_size()
		assert_bool(dialog.size.x <= room.x and dialog.size.y <= room.y) \
			.override_failure_message("%s: %v in %v" % [PreferencesDialog.PAGES[page], dialog.size, room]).is_true()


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
	dialog.show_page(1)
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
