extends GdUnitTestSuite
## The action registry (M6-05) and the shortcut editor (M6-06): every command has
## an id and keys that can be changed, conflicts are named before a key moves, and
## the changes are kept in user://shortcuts.json.

const CMD: int = KEY_MASK_CMD_OR_CTRL

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("shortcuts")
	AppSettings.folder = _folder
	DirAccess.remove_absolute(_folder.path_join(Actions.FILE_NAME))
	DirAccess.remove_absolute(AppSettings.settings_file())
	AppSettings.reset()


func after_test() -> void:
	AppSettings.folder = "user://"
	AppSettings.reset()


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _key(keycode: Key, command: bool = false, shift: bool = false) -> InputEventKey:
	return KeyPresses.key(keycode, command, shift)


func _menus(screen: MainScreen) -> Array[PopupMenu]:
	var found: Array[PopupMenu] = []
	for node: Node in screen.find_children("*", "PopupMenu", true, false):
		var menu: PopupMenu = node as PopupMenu
		# The menu bar's menus and the Brush submenu, not dropdown lists.
		if menu.get_parent() is MenuBar or menu.name == "Brush":
			found.append(menu)
	return found


func _editor(screen: MainScreen) -> ShortcutEditor:
	screen.run_edit_item(MainScreen.EditItem.PREFERENCES)
	var dialog: PreferencesDialog = screen.find_child("Preferences", true, false) as PreferencesDialog
	dialog.show_page(PreferencesDialog.PAGES.find("Shortcuts"))
	return dialog.get_shortcut_editor()


func _dialog(screen: MainScreen) -> PreferencesDialog:
	return screen.find_child("Preferences", true, false) as PreferencesDialog


# The registry ----------------------------------------------------------------------------

func test_every_menu_item_and_tool_has_an_action() -> void:
	var screen: MainScreen = _screen()
	var actions: Actions = screen.actions
	var labels: Array[String] = []
	for action_id: StringName in actions.ids():
		labels.append(actions.get_action(action_id).full_name())
	var missing: Array[String] = []
	for menu: PopupMenu in _menus(screen):
		for at: int in menu.item_count:
			if menu.is_item_separator(at) or menu.get_item_submenu_node(at) != null:
				continue
			var group: String = "Edit > Brush" if menu.name == "Brush" else String(menu.name)
			var text: String = menu.get_item_text(at)
			# The Undo and Redo items name their step; the 32-layer note is added when full.
			if group == "Edit" and (text.begins_with("Undo") or text.begins_with("Redo")):
				text = text.substr(0, 4)
			var full: String = "%s > %s" % [group, text.trim_suffix("…")]
			if not labels.has(full):
				missing.append(full)
	assert_array(missing).is_empty()
	for tool: Tool in screen.session.tools.get_tools():
		assert_bool(actions.has_action(MainScreen.tool_action(tool.id))).is_true()
	for other: StringName in [&"swap_colors", &"toggle_cycling", &"cancel"]:
		assert_bool(actions.has_action(other)).is_true()
	assert_int(actions.ids().size()).is_greater(70)


func test_no_two_actions_share_a_default_key() -> void:
	var actions: Actions = _screen().actions
	var holders: Dictionary[int, String] = {}
	var clashes: Array[String] = []
	for action_id: StringName in actions.ids():
		for key: int in actions.get_action(action_id).defaults:
			if holders.has(key):
				clashes.append("%s: %s and %s" % [Actions.key_text(key), holders[key], action_id])
			holders[key] = String(action_id)
			assert_str(Actions.refusal(key)).is_empty()
	assert_array(clashes).is_empty()


func test_menus_show_the_keys_and_follow_changes() -> void:
	var screen: MainScreen = _screen()
	var file: PopupMenu = screen.find_child("File", true, false) as PopupMenu
	var save: int = file.get_item_index(MainScreen.FileItem.SAVE)
	var export: int = file.get_item_index(MainScreen.FileItem.EXPORT)
	assert_int(file.get_item_accelerator(save)).is_equal(Actions.for_platform(CMD | KEY_S))
	assert_int(file.get_item_accelerator(export)).is_equal(KEY_NONE)
	screen.actions.assign(&"export", Actions.for_platform(CMD | KEY_E), true)
	assert_int(file.get_item_accelerator(export)).is_equal(Actions.for_platform(CMD | KEY_E))
	screen.actions.clear_keys(&"save")
	assert_int(file.get_item_accelerator(save)).is_equal(KEY_NONE)


func test_new_keys_run_their_action_and_the_old_ones_stop() -> void:
	var screen: MainScreen = _screen()
	var actions: Actions = screen.actions
	actions.assign(&"tool_eraser", KEY_Q, true)
	assert_bool(screen.handle_key(_key(KEY_Q))).is_true()
	assert_str(String(screen.session.tools.active_tool.id)).is_equal("eraser")
	assert_bool(screen.handle_key(_key(KEY_E))).is_false()
	var tip: String = screen.toolbox.get_button(&"eraser").tooltip_text
	assert_str(tip).is_equal("%s (Q)" % screen.session.tools.get_tool(&"eraser").label)
	# Any key can go to any action, menu items included.
	actions.assign(&"tile_mode", Actions.for_platform(CMD | KEY_T), true)
	assert_bool(screen.handle_key(_key(KEY_T, true))).is_true()
	assert_bool(screen.session.tile_mode).is_true()
	# Tab is taken before it moves the focus, whatever it is given to.
	actions.assign(&"tile_mode", KEY_TAB, false)
	assert_bool(screen.handle_key(_key(KEY_TAB))).is_true()
	assert_bool(screen.session.tile_mode).is_false()
	assert_bool(screen.clock.enabled).is_true()


func test_actions_that_cannot_run_leave_the_key_alone() -> void:
	var screen: MainScreen = _screen()
	# Nothing selected: Delete and Enter are not used, as their menu items are greyed out.
	assert_bool(screen.handle_key(_key(KEY_DELETE))).is_false()
	assert_bool(screen.handle_key(_key(KEY_ENTER))).is_false()
	screen.actions.assign(&"layer_merge_down", KEY_J, true)
	assert_int(screen.session.document.layer_count()).is_equal(1)
	assert_bool(screen.handle_key(_key(KEY_J))).is_false()
	assert_bool(screen.handle_key(_key(KEY_A, true))).is_true()
	assert_bool(screen.handle_key(_key(KEY_DELETE))).is_true()


func test_a_key_belongs_to_one_action() -> void:
	var actions: Actions = _screen().actions
	var save: int = Actions.for_platform(CMD | KEY_S)
	actions.assign(&"export", save, false)
	assert_str(String(actions.owner_of(save).id)).is_equal("export")
	assert_array(actions.get_action(&"save").keys).is_empty()
	# Putting back Save's default takes the key back.
	actions.reset(&"save")
	assert_str(String(actions.owner_of(save).id)).is_equal("save")
	assert_array(actions.get_action(&"export").keys).is_empty()
	# Space pans, and a modifier alone is no key.
	actions.assign(&"save", KEY_SPACE, false)
	actions.assign(&"save", KEY_SHIFT, false)
	assert_array(actions.get_action(&"save").keys).is_equal([save])
	assert_str(Actions.refusal(KEY_SPACE)).is_not_empty()


func test_keys_are_written_the_same_on_every_platform() -> void:
	var command: int = Actions.for_platform(CMD | KEY_MASK_SHIFT | KEY_S)
	assert_str(Actions.portable_text(command)).is_equal("Cmd+Shift+S")
	for key: int in [command, KEY_X, KEY_DELETE, KEY_KP_ENTER, KEY_F5, KEY_BRACKETLEFT | KEY_MASK_ALT,
			Actions.for_platform(CMD | KEY_COMMA), KEY_TAB | KEY_MASK_SHIFT]:
		assert_int(Actions.parse_key(Actions.portable_text(key))).override_failure_message(Actions.portable_text(key)) \
			.is_equal(key)
	for junk: String in ["", "Cmd+", "Hyper+S", "NoSuchKey", "+"]:
		assert_int(Actions.parse_key(junk)).override_failure_message(junk).is_equal(KEY_NONE)


# The file --------------------------------------------------------------------------------

func test_changed_keys_are_kept_between_sessions() -> void:
	var screen: MainScreen = _screen()
	var actions: Actions = screen.actions
	actions.assign(&"tool_eraser", KEY_Q, true)
	actions.assign(&"export", Actions.for_platform(CMD | KEY_E), true)
	actions.clear_keys(&"swap_colors")
	assert_str(actions.save_file(_folder)).is_empty()
	var text: String = FileAccess.get_file_as_string(_folder.path_join(Actions.FILE_NAME))
	# Only what differs from the defaults is written.
	assert_str(text).contains("tool_eraser").contains("export").contains("swap_colors").not_contains("\"save\"")
	var later: MainScreen = _screen()
	later.actions.load_file(_folder)
	assert_array(later.actions.get_action(&"tool_eraser").keys).is_equal([KEY_Q])
	assert_array(later.actions.get_action(&"export").keys).is_equal([Actions.for_platform(CMD | KEY_E)])
	assert_array(later.actions.get_action(&"swap_colors").keys).is_empty()
	assert_array(later.actions.get_action(&"save").keys).is_equal([Actions.for_platform(CMD | KEY_S)])


func test_a_bad_file_spoils_only_what_is_bad() -> void:
	var actions: Actions = _screen().actions
	var path: String = _folder.path_join(Actions.FILE_NAME)
	for text: String in ["not json", "[1]", "{\"keys\": 3}", "{\"keys\": {\"save\": \"Cmd+S\"}}"]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		actions.load_file(_folder)
		for action_id: StringName in actions.ids():
			assert_bool(actions.get_action(action_id).is_default()).override_failure_message(text).is_true()
	# Unknown actions and keys are left out; X given to Export leaves Swap without it;
	# a key given twice goes to the first action.
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"keys\": {\"no_such_action\": [\"F2\"], \"export\": [\"X\", \"Bogus+Q\", \"Space\"], " \
		+ "\"open\": [\"X\", \"F3\"]}}")
	file.close()
	actions.load_file(_folder)
	assert_array(actions.get_action(&"export").keys).is_equal([KEY_X])
	assert_array(actions.get_action(&"open").keys).is_equal([KEY_F3])
	assert_array(actions.get_action(&"swap_colors").keys).is_empty()
	assert_array(actions.get_action(&"save").keys).is_equal([Actions.for_platform(CMD | KEY_S)])


func test_tests_never_read_the_users_shortcuts() -> void:
	var screen: MainScreen = _screen()
	screen.actions.assign(&"save", KEY_F2, true)
	screen.actions.save_file(_folder)
	var other: MainScreen = _screen()
	assert_bool(other.actions.get_action(&"save").is_default()).is_true()


# The editor ------------------------------------------------------------------------------

func test_the_page_lists_every_action_with_its_keys() -> void:
	var screen: MainScreen = _screen()
	var editor: ShortcutEditor = _editor(screen)
	assert_bool(editor.is_visible_in_tree()).is_true()
	var list: Tree = editor.find_child("ShortcutList", true, false) as Tree
	var rows: int = 0
	var groups: Array[String] = []
	for group: TreeItem in list.get_root().get_children():
		groups.append(group.get_text(0))
		rows += group.get_child_count()
	assert_int(rows).is_equal(screen.actions.ids().size())
	assert_array(groups).contains(["File", "Edit", "Edit > Brush", "Tools", "Palette", "Playback", "Canvas"])
	assert_str(editor.keys_shown(&"redo")).is_equal(screen.actions.get_action(&"redo").keys_text())
	assert_str(editor.keys_shown(&"redo")).contains(", ")


func test_set_key_replaces_and_add_key_adds() -> void:
	var screen: MainScreen = _screen()
	var editor: ShortcutEditor = _editor(screen)
	editor.select_action(&"export")
	editor.start_capture(true)
	assert_bool(editor.is_capturing()).is_true()
	assert_str(editor.get_note()).contains("File > Export Picture")
	# A modifier alone waits for the key that goes with it.
	assert_bool(editor.capture(_key(KEY_SHIFT))).is_true()
	assert_bool(editor.is_capturing()).is_true()
	editor.capture(_key(KEY_E, true, true))
	assert_bool(editor.is_capturing()).is_false()
	var first: int = Actions.for_platform(CMD | KEY_MASK_SHIFT | KEY_E)
	assert_array(screen.actions.get_action(&"export").keys).is_equal([first])
	assert_str(editor.keys_shown(&"export")).is_equal(Actions.key_text(first))
	editor.start_capture(false)
	editor.capture(_key(KEY_F6))
	assert_array(screen.actions.get_action(&"export").keys).is_equal([first, KEY_F6])
	editor.start_capture(true)
	editor.capture(_key(KEY_F7))
	assert_array(screen.actions.get_action(&"export").keys).is_equal([KEY_F7])


func test_a_conflict_is_named_and_moved_only_when_asked() -> void:
	var screen: MainScreen = _screen()
	var editor: ShortcutEditor = _editor(screen)
	var use_here: Button = editor.find_child("UseHere", true, false) as Button
	assert_bool(use_here.visible).is_false()
	editor.select_action(&"export")
	editor.start_capture(true)
	editor.capture(_key(KEY_S, true))
	var save: int = Actions.for_platform(CMD | KEY_S)
	assert_str(editor.get_note()).is_equal("%s is used by File > Save." % Actions.key_text(save))
	assert_bool(use_here.visible).is_true()
	assert_array(screen.actions.get_action(&"export").keys).is_empty()
	assert_str(String(screen.actions.owner_of(save).id)).is_equal("save")
	use_here.pressed.emit()
	assert_str(String(screen.actions.owner_of(save).id)).is_equal("export")
	assert_array(screen.actions.get_action(&"save").keys).is_empty()
	assert_bool(use_here.visible).is_false()
	assert_str(editor.keys_shown(&"save")).is_empty()


func test_refused_keys_and_escape() -> void:
	var screen: MainScreen = _screen()
	var editor: ShortcutEditor = _editor(screen)
	var dialog: PreferencesDialog = _dialog(screen)
	editor.select_action(&"save")
	editor.start_capture(true)
	assert_bool(dialog.dialog_close_on_escape).is_false()
	editor.capture(_key(KEY_SPACE))
	assert_str(editor.get_note()).is_equal(Actions.RESERVED[KEY_SPACE])
	assert_bool(dialog.dialog_close_on_escape).is_true()
	editor.start_capture(true)
	editor.capture(_key(KEY_ESCAPE))
	assert_bool(editor.is_capturing()).is_false()
	assert_str(editor.get_note()).is_empty()
	assert_bool(screen.actions.get_action(&"save").is_default()).is_true()
	editor.start_capture(true)
	editor.capture(_key(KEY_S, true))
	assert_str(editor.get_note()).contains("already has")


func test_clear_default_and_all_defaults() -> void:
	var screen: MainScreen = _screen()
	var editor: ShortcutEditor = _editor(screen)
	var clear: Button = editor.find_child("Clear", true, false) as Button
	var default: Button = editor.find_child("Default", true, false) as Button
	editor.select_action(&"undo")
	assert_bool(default.disabled).is_true()
	clear.pressed.emit()
	assert_array(screen.actions.get_action(&"undo").keys).is_empty()
	assert_bool(clear.disabled).is_true()
	assert_bool(default.disabled).is_false()
	default.pressed.emit()
	assert_bool(screen.actions.get_action(&"undo").is_default()).is_true()
	screen.actions.clear_keys(&"redo")
	screen.actions.assign(&"export", KEY_F9, true)
	(editor.find_child("AllDefaults", true, false) as Button).pressed.emit()
	for action_id: StringName in screen.actions.ids():
		assert_bool(screen.actions.get_action(action_id).is_default()).is_true()


func test_ok_saves_the_keys_and_cancel_puts_them_back() -> void:
	var screen: MainScreen = _screen()
	var editor: ShortcutEditor = _editor(screen)
	var dialog: PreferencesDialog = _dialog(screen)
	var path: String = _folder.path_join(Actions.FILE_NAME)
	editor.select_action(&"export")
	editor.start_capture(true)
	editor.capture(_key(KEY_F8))
	# Changes work at once, before OK.
	assert_str(KeyPresses.action_of(screen, _key(KEY_F8))).is_equal("export")
	dialog.get_cancel_button().pressed.emit()
	assert_str(KeyPresses.action_of(screen, _key(KEY_F8))).is_empty()
	assert_bool(FileAccess.file_exists(path)).is_false()
	editor = _editor(screen)
	editor.select_action(&"export")
	editor.start_capture(true)
	editor.capture(_key(KEY_F8))
	dialog.get_ok_button().pressed.emit()
	assert_bool(FileAccess.file_exists(path)).is_true()
	var later: Actions = _screen().actions
	later.load_file(_folder)
	assert_array(later.get_action(&"export").keys).is_equal([KEY_F8])
