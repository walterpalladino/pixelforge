extends GdUnitTestSuite
## M6-17: Help > Licences, what PixelForge is made with and on what terms.

const LOGICAL_WINDOW: Vector2i = Vector2i(640, 360)


func before_test() -> void:
	AppSettings.folder = create_temp_dir("licenses")


func after_test() -> void:
	AppSettings.folder = "user://"


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func _dialog() -> LicensesDialog:
	var dialog: LicensesDialog = auto_free(LicensesDialog.new())
	add_child(dialog)
	return dialog


## The text of a section, without BBCode.
func _page(dialog: LicensesDialog, title: String) -> String:
	dialog.show_section(dialog.section_titles().find(title))
	assert_str(dialog.get_section()).is_equal(title)
	return dialog.get_page_text()


func test_pixelforge_is_mit_licensed() -> void:
	var own: String = FileAccess.get_file_as_string(LicensesDialog.OWN_LICENSE)
	assert_str(own).starts_with("MIT License").contains("Copyright (c) 2026")
	var page: String = _page(_dialog(), "PixelForge")
	assert_str(page).contains("PixelForge " + str(ProjectSettings.get_setting("application/config/version")))
	assert_str(page).contains("MIT License").contains("THE SOFTWARE IS PROVIDED \"AS IS\"")


func test_godot_and_the_pixel_font_are_credited() -> void:
	var dialog: LicensesDialog = _dialog()
	assert_str(_page(dialog, "Godot Engine")).contains("Godot Engine contributors")
	var font: String = _page(dialog, "Pixel font")
	assert_str(font).contains("Daniel Hepper").contains("Marcel Sondaar").contains("public domain") \
		.contains("License: Public Domain")


func test_the_palette_sources_are_listed() -> void:
	var page: String = _page(_dialog(), "Built-in palettes")
	for credit: String in ["Pepto", "DawnBringer 16", "PICO-8", "pico8.hex", "vga_mode13h.hex"]:
		assert_str(page).contains(credit)
	# The README's table, not its Markdown.
	assert_str(page).not_contains("|---|").not_contains("builtin_palettes.gd")


func test_every_part_of_godot_and_its_licence_is_there() -> void:
	var dialog: LicensesDialog = _dialog()
	var parts: String = _page(dialog, "Parts of Godot")
	for component: Dictionary in Engine.get_copyright_info():
		assert_str(parts).contains(str(component["name"]))
	var titles: PackedStringArray = dialog.section_titles()
	assert_int(LicensesDialog.license_names().size()).is_greater(5)
	for license_name: String in LicensesDialog.license_names():
		assert_bool(titles.has("  " + license_name)).override_failure_message(license_name).is_true()
	var expat: String = _page(dialog, "  Expat")
	assert_str(expat).contains("Permission is hereby granted")


func test_hard_wrapped_paragraphs_are_joined() -> void:
	var long_line: String = "Permission is hereby granted, free of charge, to any person"
	assert_str(LicensesDialog.plain(long_line + "\nobtaining a copy.\n\nNext [one]")) \
		.is_equal(long_line + " obtaining a copy.\n\nNext [lb]one]")
	# Short and indented lines stay apart.
	assert_str(LicensesDialog.plain("Title\nline")).is_equal("Title\nline")
	assert_str(LicensesDialog.plain(long_line + "\n    0x0C => 0000")).is_equal(long_line + "\n    0x0C => 0000")


func test_the_licence_texts_use_only_glyphs_the_pixel_font_has() -> void:
	var font: Font = AppTheme.named(AppTheme.DEFAULT).default_font
	var dialog: LicensesDialog = _dialog()
	var missing: PackedStringArray = []
	for at: int in dialog.section_titles().size():
		dialog.show_section(at)
		var text: String = dialog.get_page_text()
		for index: int in text.length():
			var code: int = text.unicode_at(index)
			if code > 13 and not font.has_char(code) and not missing.has(text[index]):
				missing.append(text[index])
	assert_array(Array(missing)).is_empty()


func test_help_and_about_open_the_licences() -> void:
	var screen: MainScreen = _screen()
	screen.run_help_item(MainScreen.HelpItem.LICENSES)
	var dialog: LicensesDialog = screen.get_licenses_dialog()
	assert_bool(dialog.visible).is_true()
	assert_str(dialog.get_section()).is_equal("PixelForge")
	dialog.hide()
	var about: AcceptDialog = screen.find_child("About", true, false) as AcceptDialog
	screen.run_help_item(MainScreen.HelpItem.ABOUT)
	about.custom_action.emit(&"licenses")
	assert_bool(about.visible).is_false()
	assert_bool(dialog.visible).is_true()
	dialog.hide()


func test_the_licences_fit_the_smallest_window() -> void:
	var screen: MainScreen = _screen()
	var dialog: LicensesDialog = screen.get_licenses_dialog()
	dialog.theme = AppTheme.named(AppTheme.DEFAULT)
	dialog.reset_size()
	var needed: Vector2 = dialog.get_contents_minimum_size()
	assert_bool(needed.x <= LOGICAL_WINDOW.x and needed.y + 40 <= LOGICAL_WINDOW.y) \
		.override_failure_message("needs %s" % needed).is_true()


func test_the_test_framework_is_not_shipped() -> void:
	var presets: ConfigFile = ConfigFile.new()
	assert_int(presets.load("res://export_presets.cfg")).is_equal(OK)
	for section: String in presets.get_sections():
		if presets.has_section_key(section, "exclude_filter"):
			assert_str(str(presets.get_value(section, "exclude_filter"))).contains("addons/*")
