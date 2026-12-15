extends GdUnitTestSuite
## Preferences (AppSettings and Edit > Preferences): the trackpad scroll speed.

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


func _pan(screen: MainScreen, delta: Vector2) -> Vector2:
	var area: CanvasArea = screen.find_children("*", "CanvasArea", true, false)[0] as CanvasArea
	var before: Vector2 = area.layout.offset
	var gesture: InputEventPanGesture = InputEventPanGesture.new()
	gesture.delta = delta
	area._gui_input(gesture)
	return area.layout.offset - before


func test_settings_are_kept_between_sessions() -> void:
	AppSettings.pan_speed = 0.35
	assert_str(AppSettings.save_file()).is_empty()
	AppSettings.reset()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal_approx(0.35, 0.000001)


func test_missing_or_bad_settings_give_the_defaults() -> void:
	AppSettings.pan_speed = 2.0
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	for text: String in ["not json", "{\"pan_speed\": 99}", "{\"pan_speed\": \"fast\"}", "[1, 2]"]:
		_write(text)
		AppSettings.pan_speed = 2.0
		AppSettings.load_file()
		assert_float(AppSettings.pan_speed).override_failure_message(text).is_equal(1.0)


func test_trackpad_scrolling_follows_the_speed() -> void:
	var screen: MainScreen = _screen()
	var standard: Vector2 = _pan(screen, Vector2(0.0, 2.0))
	assert_that(standard).is_equal(Vector2(0.0, -2.0 * CanvasArea.PAN_GESTURE_SPEED))
	AppSettings.pan_speed = 0.25
	screen.apply_settings()
	assert_that(_pan(screen, Vector2(0.0, 2.0))).is_equal(standard * 0.25)


func test_the_dialog_previews_keeps_or_goes_back() -> void:
	var screen: MainScreen = _screen()
	var menu: PopupMenu = screen.find_child("Edit", true, false) as PopupMenu
	var labels: Array[String] = []
	for at: int in menu.item_count:
		labels.append(menu.get_item_text(at))
	assert_array(labels).contains(["Preferences…"])
	screen.run_edit_item(MainScreen.EditItem.PREFERENCES)
	var dialog: PreferencesDialog = screen.find_child("Preferences", true, false) as PreferencesDialog
	assert_bool(dialog.visible).is_true()
	assert_float(dialog.get_pan_speed()).is_equal(1.0)
	assert_str((dialog.find_child("PanSpeedText", true, false) as Label).text).is_equal("100 %")
	dialog.set_pan_speed(0.5)
	# Shown at once, not saved yet.
	assert_that(_pan(screen, Vector2(2.0, 0.0))).is_equal(Vector2(-8.0, 0.0))
	assert_bool(FileAccess.file_exists(AppSettings.settings_file())).is_false()
	dialog.get_cancel_button().pressed.emit()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	assert_that(_pan(screen, Vector2(2.0, 0.0))).is_equal(Vector2(-16.0, 0.0))
	screen.run_edit_item(MainScreen.EditItem.PREFERENCES)
	dialog.set_pan_speed(0.5)
	dialog.get_ok_button().pressed.emit()
	assert_float(AppSettings.pan_speed).is_equal(0.5)
	AppSettings.reset()
	AppSettings.load_file()
	assert_float(AppSettings.pan_speed).is_equal(0.5)
	assert_that(_pan(screen, Vector2(2.0, 0.0))).is_equal(Vector2(-8.0, 0.0))


func test_tests_never_read_the_users_settings() -> void:
	AppSettings.pan_speed = 0.2
	AppSettings.save_file()
	AppSettings.reset()
	var screen: MainScreen = _screen()
	assert_float(AppSettings.pan_speed).is_equal(1.0)
	assert_that(_pan(screen, Vector2(1.0, 0.0))).is_equal(Vector2(-8.0, 0.0))
