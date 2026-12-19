extends GdUnitTestSuite
## macOS's Screen Recording permission (ScreenPermission): Godot's own "permission
## missing" link hidden in every colour picker, PixelForge's warning when the Palette
## opens, "Don't show this again" kept in the settings, Preferences turning it back on.

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("screen_permission")
	AppSettings.folder = _folder
	DirAccess.remove_absolute(AppSettings.settings_file())
	AppSettings.reset()
	ScreenPermission.assume_missing = true


func after_test() -> void:
	ScreenPermission.assume_missing = false
	AppSettings.folder = "user://"
	AppSettings.reset()


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _warning(screen: MainScreen) -> ScreenPermissionDialog:
	return screen.find_child("ScreenPermissionDialog", true, false) as ScreenPermissionDialog


func test_godots_link_stays_hidden_in_a_picker() -> void:
	var picker: ColorPicker = auto_free(ColorPicker.new())
	add_child(picker)
	var row: Control = ScreenPermission.notice_of(picker)
	if row == null:
		return  # A Godot without the link: nothing to hide.
	ScreenPermission.hide_notice(picker)
	assert_bool(row.visible).is_false()
	# Godot shows it again when the permission is missing: it goes away again.
	row.show()
	await get_tree().process_frame
	assert_bool(row.visible).is_false()


func test_the_palette_shrinks_back_when_godot_shows_its_link() -> void:
	# Godot shows its long link as the Palette's picker appears (permission
	# missing), which widens the dialog; hidden again, the dialog fits again.
	var screen: MainScreen = _screen()
	var editor: PaletteEditor = screen.palette_editor
	var row: Control = ScreenPermission.notice_of(editor.picker)
	if row == null:
		return
	editor.popup_centered()
	await get_tree().process_frame
	var fitted: Vector2i = editor.size
	var centre: int = editor.position.x + editor.size.x / 2
	row.show()
	editor.reset_size()
	assert_int(editor.size.x).is_greater(fitted.x)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(row.visible).is_false()
	assert_int(editor.size.x).is_equal(fitted.x)
	assert_int(absi(editor.position.x + editor.size.x / 2 - centre)).is_less_equal(1)
	editor.hide()


func test_every_picker_of_the_app_hides_godots_link() -> void:
	var screen: MainScreen = _screen()
	var pickers: Array[ColorPicker] = [screen.palette_editor.picker]
	for button: Node in screen.find_children("*", "ColorPickerButton", true, false):
		pickers.append((button as ColorPickerButton).get_picker())
	assert_int(pickers.size()).is_greater_equal(4)
	for picker: ColorPicker in pickers:
		var row: Control = ScreenPermission.notice_of(picker)
		if row != null:
			assert_bool(row.visible).is_false()


func test_opening_the_palette_warns_once_a_session() -> void:
	var screen: MainScreen = _screen()
	var warning: ScreenPermissionDialog = _warning(screen)
	assert_object(warning).is_not_null()
	screen.palette_editor.popup_centered()
	await get_tree().process_frame
	assert_bool(warning.visible).is_true()
	assert_bool(warning.shown).is_true()
	warning.hide()
	screen.palette_editor.hide()
	screen.palette_editor.popup_centered()
	await get_tree().process_frame
	assert_bool(warning.visible).is_false()
	screen.palette_editor.hide()


func test_no_warning_with_the_permission_or_when_turned_off() -> void:
	var warning: ScreenPermissionDialog = auto_free(ScreenPermissionDialog.new())
	add_child(warning)
	ScreenPermission.assume_missing = false
	if not ScreenPermission.missing():
		assert_bool(warning.offer()).is_false()
	ScreenPermission.assume_missing = true
	AppSettings.screen_recording_warning = false
	assert_bool(warning.offer()).is_false()
	AppSettings.screen_recording_warning = true
	assert_bool(warning.offer()).is_true()
	warning.hide()


func test_dont_show_again_is_kept_in_the_settings() -> void:
	var warning: ScreenPermissionDialog = auto_free(ScreenPermissionDialog.new())
	add_child(warning)
	assert_bool(warning.offer()).is_true()
	warning.set_dont_show_again(true)
	warning.hide()
	assert_bool(AppSettings.screen_recording_warning).is_false()
	AppSettings.reset()
	AppSettings.load_file()
	assert_bool(AppSettings.screen_recording_warning).is_false()
	# Closed without the box ticked: it stays on.
	AppSettings.reset()
	var again: ScreenPermissionDialog = auto_free(ScreenPermissionDialog.new())
	add_child(again)
	assert_bool(again.offer()).is_true()
	again.hide()
	assert_bool(AppSettings.screen_recording_warning).is_true()


func test_a_bad_value_in_the_file_keeps_the_warning_on() -> void:
	var file: FileAccess = FileAccess.open(AppSettings.settings_file(), FileAccess.WRITE)
	file.store_string("{\"screen_recording_warning\": \"no\"}")
	file.close()
	AppSettings.load_file()
	assert_bool(AppSettings.screen_recording_warning).is_true()


func test_preferences_turn_the_warning_back_on() -> void:
	AppSettings.screen_recording_warning = false
	var screen: MainScreen = _screen()
	screen.run_edit_item(MainScreen.EditItem.PREFERENCES)
	var dialog: PreferencesDialog = screen.find_child("Preferences", true, false) as PreferencesDialog
	var box: CheckBox = dialog.find_child("ScreenRecordingWarning", true, false) as CheckBox
	assert_bool(box.button_pressed).is_false()
	dialog.set_screen_recording_warning(true)
	assert_bool(AppSettings.screen_recording_warning).is_true()
	dialog.hide()
