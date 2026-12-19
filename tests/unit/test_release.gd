extends GdUnitTestSuite
## Release setup (M6-13, M6-14): the export presets, the app icon and the packaging
## files the Build workflow (tools/build_all.sh) puts in each archive.

const PRESETS: String = "res://export_presets.cfg"
const PLATFORMS: Dictionary[String, String] = {
	"PixelForge Windows": "Windows Desktop", "PixelForge Linux": "Linux", "PixelForge macOS": "macOS",
}


func _presets() -> ConfigFile:
	var file: ConfigFile = ConfigFile.new()
	assert_int(file.load(PRESETS)).is_equal(OK)
	return file


## Preset section ("preset.0") by name.
func _sections(file: ConfigFile) -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	for section: String in file.get_sections():
		if not section.ends_with(".options"):
			found[str(file.get_value(section, "name"))] = section
	return found


func test_one_preset_per_desktop_platform() -> void:
	var file: ConfigFile = _presets()
	var sections: Dictionary[String, String] = _sections(file)
	assert_array(sections.keys()).contains_exactly_in_any_order(PLATFORMS.keys())
	for preset: String in PLATFORMS:
		assert_str(str(file.get_value(sections[preset], "platform"))).is_equal(PLATFORMS[preset])


func test_the_compatibility_renderer_everywhere() -> void:
	assert_str(str(ProjectSettings.get_setting("rendering/renderer/rendering_method"))).is_equal("gl_compatibility")


func test_versions_follow_the_project() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version")
	var file: ConfigFile = _presets()
	var sections: Dictionary[String, String] = _sections(file)
	var windows: String = sections["PixelForge Windows"] + ".options"
	var mac: String = sections["PixelForge macOS"] + ".options"
	assert_str(str(file.get_value(windows, "application/file_version"))).is_equal(version + ".0")
	assert_str(str(file.get_value(windows, "application/product_version"))).is_equal(version + ".0")
	assert_str(str(file.get_value(mac, "application/short_version"))).is_equal(version)
	assert_str(str(file.get_value(mac, "application/version"))).is_equal(version)


## The Build workflow takes a tag's release notes from its CHANGELOG.md section.
func test_the_changelog_has_notes_for_this_version() -> void:
	var version: String = ProjectSettings.get_setting("application/config/version")
	var text: String = FileAccess.get_file_as_string("res://CHANGELOG.md")
	var lines: PackedStringArray = text.split("\n")
	var at: int = lines.find("## " + version)
	assert_int(at).override_failure_message("CHANGELOG.md has no \"## %s\" section" % version).is_greater_equal(0)
	var notes: int = 0
	for line: String in lines.slice(at + 1):
		if line.begins_with("## "):
			break
		if not line.strip_edges().is_empty():
			notes += 1
	assert_int(notes).is_greater(0)


func test_files_read_at_run_time_are_exported_and_dev_files_are_not() -> void:
	var file: ConfigFile = _presets()
	for section: String in _sections(file).values():
		var include: String = file.get_value(section, "include_filter")
		var exclude: String = file.get_value(section, "exclude_filter")
		for pattern: String in ["assets/palettes/*.hex", "assets/godot_export/*.txt", "assets/fonts/*.txt",
				"docs/MANUAL.md", "LICENSE", "assets/palettes/README.md"]:
			assert_str(include).contains(pattern)
		for pattern: String in ["addons/*", "tests/*", "tools/*", "resources/*", "packaging/*"]:
			assert_str(exclude).contains(pattern)
	# What the include filter names is there.
	assert_bool(FileAccess.file_exists("res://assets/fonts/font8x8-LICENSE.txt")).is_true()
	assert_bool(FileAccess.file_exists("res://assets/godot_export/pixelforge_cycle_clock.gd.txt")).is_true()
	assert_bool(FileAccess.file_exists(ManualText.PATH)).is_true()


func test_the_app_icon_and_unsigned_mac_build() -> void:
	var file: ConfigFile = _presets()
	var sections: Dictionary[String, String] = _sections(file)
	for preset: String in ["PixelForge Windows", "PixelForge macOS"]:
		var icon: String = file.get_value(sections[preset] + ".options", "application/icon")
		assert_bool(FileAccess.file_exists(icon)).override_failure_message(icon).is_true()
	var picture: Image = Image.load_from_file("res://assets/icons/app/pixelforge_1024.png")
	assert_that(picture.get_size()).is_equal(Vector2i(1024, 1024))
	assert_str(str(ProjectSettings.get_setting("application/config/icon"))).is_equal("res://icon.svg")
	var mac: String = sections["PixelForge macOS"] + ".options"
	# Ad-hoc signed (the app must be signed to run on Apple silicon), not notarized.
	assert_str(str(file.get_value(mac, "codesign/codesign"))).is_equal("1")
	assert_str(str(file.get_value(mac, "notarization/notarization"))).is_equal("0")
	assert_str(str(file.get_value(mac, "application/additional_plist_content"))).contains("<string>pforge</string>")


func test_every_archive_says_how_to_open_an_unsigned_app() -> void:
	for system: String in ["windows", "macos", "linux"]:
		var path: String = ProjectSettings.globalize_path("res://packaging/%s/README.txt" % system)
		assert_bool(FileAccess.file_exists(path)).override_failure_message(path).is_true()
	# The manual goes into every archive too.
	assert_str(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://tools/build_all.sh"))) \
		.contains('cp docs/MANUAL.md LICENSE "$stage/"')
	var mac: String = FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://packaging/macos/README.txt"))
	assert_str(mac).contains("Open Anyway").contains("xattr -dr com.apple.quarantine")
	var windows: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://packaging/windows/README.txt"))
	assert_str(windows).contains("Run anyway")
	for linux_file: String in ["install.sh", "pixelforge.desktop", "pixelforge.xml", "pixelforge.png"]:
		assert_bool(FileAccess.file_exists(ProjectSettings.globalize_path("res://packaging/linux/" + linux_file))) \
			.override_failure_message(linux_file).is_true()


func test_a_document_given_on_the_command_line_opens() -> void:
	var folder: String = create_temp_dir("release")
	var path: String = folder.path_join("given.pforge")
	assert_str(DocumentFile.write(Document.create(Vector2i(8, 8)), path)).is_empty()
	assert_str(MainScreen.document_argument(["--path", ".", "picture.png", path])).is_equal(path)
	assert_str(MainScreen.document_argument(["missing.pforge"])).is_empty()
	assert_str(MainScreen.document_argument([])).is_empty()
