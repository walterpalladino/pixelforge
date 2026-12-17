extends GdUnitTestSuite
## M6-16: the user manual (docs/MANUAL.md) and the Help menu that shows it, with
## the list of keyboard shortcuts.

const LOGICAL_WINDOW: Vector2i = Vector2i(640, 360)


func before_test() -> void:
	AppSettings.folder = create_temp_dir("help")


func after_test() -> void:
	AppSettings.folder = "user://"


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _section(title: String) -> ManualText.Section:
	for section: ManualText.Section in ManualText.sections(ManualText.read(), false):
		if section.title == title:
			return section
	return null


## The Shortcuts table of the manual: "Group > Command" to its keys as written.
func _manual_keys() -> Dictionary[String, String]:
	var keys: Dictionary[String, String] = {}
	var inside: bool = false
	for line: String in ManualText.read().split("\n"):
		if line.begins_with("## "):
			inside = line == "## Shortcuts"
		elif inside and line.begins_with("| ") and not line.begins_with("| ---") \
				and not line.begins_with("| Command"):
			var cells: PackedStringArray = line.trim_prefix("|").trim_suffix("|").split("|")
			keys[cells[0].strip_edges()] = cells[1].strip_edges()
	return keys


## An action's default keys as the manual writes them: "Ctrl+Shift+Z, Ctrl+Y".
## The keypad Enter goes without saying.
func _written(action: Actions.Action) -> String:
	var texts: PackedStringArray = []
	for key: int in action.defaults:
		if key & KEY_CODE_MASK == KEY_KP_ENTER:
			continue
		var text: String = Actions.portable_text(key).replace("Cmd+", "Ctrl+")
		texts.append(text.replace("Comma", ","))
	return ", ".join(texts)


# The manual ----------------------------------------------------------------------------

func test_the_manual_ships_and_has_its_sections() -> void:
	var titles: PackedStringArray = []
	for section: ManualText.Section in ManualText.sections(ManualText.read(), false):
		titles.append(section.title)
		assert_str(section.bbcode).override_failure_message(section.title).is_not_empty()
	assert_str(titles[0]).is_equal(ManualText.FIRST_TITLE)
	for title: String in ["Your first picture", "Tools", "Colour cycling", "Layers", "Files, import and export",
			"Preferences", "Saving and safety", "Shortcuts", "Troubleshooting"]:
		assert_bool(titles.has(title)).override_failure_message(title).is_true()


func test_every_link_in_the_manual_goes_to_a_section() -> void:
	var anchors: PackedStringArray = []
	for section: ManualText.Section in ManualText.sections(ManualText.read(), false):
		anchors.append(section.anchor)
	var links: RegEx = RegEx.create_from_string("\\]\\(#([^)]+)\\)")
	var found: Array[RegExMatch] = links.search_all(ManualText.read())
	assert_int(found.size()).is_greater(10)
	for link: RegExMatch in found:
		assert_bool(anchors.has(link.get_string(1))).override_failure_message(link.get_string(1)).is_true()


func test_the_manual_lists_every_default_key() -> void:
	var screen: MainScreen = _screen()
	var manual: Dictionary[String, String] = _manual_keys()
	var listed: Array[String] = []
	for id: StringName in screen.actions.ids():
		var action: Actions.Action = screen.actions.get_action(id)
		if action.defaults.is_empty():
			continue
		var name_of: String = action.full_name()
		listed.append(name_of)
		assert_bool(manual.has(name_of)).override_failure_message("not in the manual: " + name_of).is_true()
		if manual.has(name_of):
			assert_str(manual[name_of]).override_failure_message(name_of).is_equal(_written(action))
	for name_of: String in manual:
		assert_bool(listed.has(name_of)).override_failure_message("no such key: " + name_of).is_true()


func test_the_tool_keys_in_the_manual_match() -> void:
	var screen: MainScreen = _screen()
	var tools: String = _section("Tools").bbcode
	for id: StringName in screen.actions.ids():
		var action: Actions.Action = screen.actions.get_action(id)
		if action.group == "Tools":
			assert_str(tools).contains("%s[/cell][cell padding=0,1,10,3]%s[/cell]" % [action.label, _written(action)])


func test_the_manual_uses_only_glyphs_the_pixel_font_has() -> void:
	var font: Font = AppTheme.named(AppTheme.DEFAULT).default_font
	var text: String = ManualText.read()
	var missing: PackedStringArray = []
	for at: int in text.length():
		var code: int = text.unicode_at(at)
		if code != 10 and code != 13 and not font.has_char(code) and not missing.has(text[at]):
			missing.append(text[at])
	assert_array(Array(missing)).is_empty()


func test_markdown_becomes_bbcode() -> void:
	assert_str(ManualText.inline("**Save** a *copy* of `a.pforge`")) \
		.is_equal("[b]Save[/b] a [i]copy[/i] of [code]a.pforge[/code]")
	assert_str(ManualText.inline("See [Tools](#tools).")).is_equal("See [url=#tools]Tools[/url].")
	# Square brackets in the text stay text.
	assert_str(ManualText.inline("[x] 2 * 3 * 4")).is_equal("[lb]x] 2 * 3 * 4")
	assert_str(ManualText.inline("Ctrl+S", true)).is_equal("Cmd+S")
	assert_str(ManualText.anchor_of("Files, import and export")).is_equal("files-import-and-export")
	var parts: Array[ManualText.Section] = ManualText.sections(
		"# Title\n\nIntro\ntext.\n\n## Two\n\n- a\n1. b\n\n| A | B |\n| --- | --- |\n| c | d |\n", false)
	assert_int(parts.size()).is_equal(2)
	assert_str(parts[0].bbcode).is_equal("[font_size=16]Title[/font_size]\n\nIntro text.")
	assert_str(parts[1].title).is_equal("Two")
	assert_str(parts[1].bbcode).contains("[indent]- a[/indent]").contains("[indent]1. b[/indent]") \
		.contains("[table=2]").contains("[b]A[/b]").contains("d[/cell][/table]").not_contains("---")


# The Help menu --------------------------------------------------------------------------

func test_f1_opens_the_manual_and_links_change_the_section() -> void:
	var screen: MainScreen = _screen()
	assert_object(screen.actions.get_action(&"manual").keys).is_equal([KEY_F1])
	screen.actions.get_action(&"manual").run.call()
	var manual: ManualWindow = screen.get_manual_window()
	assert_bool(manual.visible).is_true()
	assert_str(manual.get_section()).is_equal(ManualText.FIRST_TITLE)
	assert_int(manual.section_titles().size()).is_greater(10)
	manual.follow("#colour-cycling")
	assert_str(manual.get_section()).is_equal("Colour cycling")
	manual.follow("#no-such-section")
	assert_str(manual.get_section()).is_equal("Colour cycling")
	manual.hide()


func test_the_shortcut_list_shows_the_keys_as_they_are_now() -> void:
	var screen: MainScreen = _screen()
	var window: ShortcutsWindow = screen.get_shortcuts_window()
	screen.run_help_item(MainScreen.HelpItem.SHORTCUTS)
	assert_bool(window.visible).is_true()
	var save: String = "File > Save: " + screen.actions.get_action(&"save").keys_text()
	assert_bool(window.listed().has(save)).override_failure_message(save).is_true()
	assert_bool(window.listed().has("Tools > Pencil: B")).is_true()
	# Commands without a key are left out.
	for line: String in window.listed():
		assert_bool(line.begins_with("Help > About PixelForge")).is_false()
	window.hide()
	screen.actions.assign(&"swap_colors", KEY_K, true)
	screen.run_help_item(MainScreen.HelpItem.SHORTCUTS)
	assert_bool(window.listed().has("Palette > Swap Primary and Secondary: K")).is_true()
	window.hide()


func test_change_shortcuts_opens_the_shortcuts_page_of_preferences() -> void:
	var screen: MainScreen = _screen()
	screen.run_help_item(MainScreen.HelpItem.SHORTCUTS)
	screen.get_shortcuts_window().custom_action.emit(&"change")
	assert_bool(screen.get_shortcuts_window().visible).is_false()
	var preferences: PreferencesDialog = screen.find_child("Preferences", true, false) as PreferencesDialog
	assert_bool(preferences.visible).is_true()
	assert_str(preferences.get_page()).is_equal("Shortcuts")
	preferences.hide()


func test_the_help_windows_fit_the_smallest_window() -> void:
	var screen: MainScreen = _screen()
	screen.theme = AppTheme.named(AppTheme.DEFAULT)
	for window: AcceptDialog in [screen.get_manual_window(), screen.get_shortcuts_window()]:
		window.theme = screen.theme
		window.reset_size()
		var needed: Vector2 = window.get_contents_minimum_size()
		assert_bool(needed.x <= LOGICAL_WINDOW.x and needed.y + 40 <= LOGICAL_WINDOW.y) \
			.override_failure_message("%s needs %s" % [window.title, needed]).is_true()
