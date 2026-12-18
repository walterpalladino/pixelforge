extends GdUnitTestSuite
## Presets, the thumbnail, the New dialog and the main screen's file handling.

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("main_screen")


func test_presets_cover_the_gdd_table() -> void:
	var presets: Array[CanvasPreset] = CanvasPreset.all()
	assert_int(presets.size()).is_equal(14)
	for preset: CanvasPreset in presets:
		assert_bool(Document.is_valid_size(preset.size)).override_failure_message(preset.label).is_true()
	assert_that(CanvasPreset.find(&"zx_spectrum").size).is_equal(Vector2i(256, 192))
	assert_float(CanvasPreset.find(&"c64_multicolor").pixel_aspect).is_equal(1.87)
	assert_object(CanvasPreset.find(&"nothing")).is_null()


func test_new_document_from_a_preset_is_clean() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	session.new_document(Vector2i(160, 200), CanvasPreset.find(&"c64_multicolor"))
	assert_that(session.document.size).is_equal(Vector2i(160, 200))
	assert_float(session.document.pixel_aspect).is_equal(1.87)
	assert_str(session.document.preset_id).is_equal("c64_multicolor")
	assert_bool(session.document.dirty).is_false()
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_thumbnail_shows_the_top_visible_pixel_and_keeps_the_shape() -> void:
	var document: Document = Document.create(Vector2i(16, 8), Palette.grayscale(16))
	document.get_layer(0).set_pixel(0, 0, 15)
	var top: Layer = document.new_layer("Top")
	top.set_pixel(0, 0, 5)
	document.add_layer(top)
	var thumbnail: Image = Thumbnail.of(document)
	assert_that(thumbnail.get_size()).is_equal(Vector2i(16, 8))
	assert_that(thumbnail.get_pixel(0, 0)).is_equal(Palette.grayscale(16).get_color(5))
	assert_float(thumbnail.get_pixel(1, 0).a).is_equal(0.0)
	top.visible = false
	assert_that(Thumbnail.of(document).get_pixel(0, 0)).is_equal(Color.WHITE)
	document.pixel_aspect = 2.0
	assert_that(Thumbnail.of(document).get_size()).is_equal(Vector2i(32, 8))
	assert_that(Thumbnail.of(Document.create(Vector2i(1024, 512))).get_size()).is_equal(Vector2i(256, 128))


func test_dialog_presets_fill_the_size_and_editing_makes_it_custom() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	dialog.select_preset(&"zx_spectrum")
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(256, 192))
	assert_str(dialog.get_preset().id).is_equal("zx_spectrum")
	dialog.set_custom_size(Vector2i(100, 192))
	assert_object(dialog.get_preset()).is_null()
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(100, 192))


func test_dialog_sizes_stay_within_limits() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	dialog.set_custom_size(Vector2i(2, 5000))
	assert_that(dialog.get_size_choice()).is_equal(Vector2i(8, 1280))


func test_dialog_reports_the_choice() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	var seen: Array[String] = []
	dialog.create_requested.connect(func(size: Vector2i, preset: CanvasPreset, _palette: Palette) -> void:
		seen.append("%s %s" % [size, preset.id if preset != null else &"custom"]))
	dialog.select_preset(&"qvga")
	dialog.confirmed.emit()
	dialog.set_custom_size(Vector2i(64, 64))
	dialog.confirmed.emit()
	assert_array(seen).is_equal(["(320, 240) qvga", "(64, 64) custom"])


func test_file_shortcuts() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	assert_str(KeyPresses.action_of(screen, _key(KEY_N, true))).is_equal("new")
	assert_str(KeyPresses.action_of(screen, _key(KEY_O, true))).is_equal("open")
	assert_str(KeyPresses.action_of(screen, _key(KEY_S, true))).is_equal("save")
	assert_str(KeyPresses.action_of(screen, _key(KEY_S, true, true))).is_equal("save_as")
	assert_str(KeyPresses.action_of(screen, _key(KEY_S))).is_empty()


func test_save_adds_the_extension_and_open_reads_it_back() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	screen.session.document.get_layer(0).set_pixel(2, 3, 1)
	var path: String = _folder.path_join("picture")
	assert_str(screen.save_to(path)).is_empty()
	assert_str(screen.session.document.file_path).is_equal(path + ".pforge")
	assert_str(screen.window_title()).is_equal("picture.pforge — PixelForge")
	screen.session.document.get_layer(0).set_pixel(4, 4, 1)
	screen.session.document.get_layer(0).mark_changed(Rect2i(4, 4, 1, 1))
	assert_str(screen.window_title()).is_equal("picture.pforge* — PixelForge")

	var other: MainScreen = auto_free(MainScreen.new())
	assert_str(other.open_path(path + ".pforge")).is_empty()
	assert_int(other.session.document.get_layer(0).get_index(2, 3)).is_equal(1)
	assert_str(other.open_path(path + ".missing")).is_not_empty()
	assert_str(other.session.document.file_path).is_equal(path + ".pforge")


func test_untitled_title_and_extension_rules() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	assert_str(screen.window_title()).is_equal("Untitled — PixelForge")
	assert_str(MainScreen.with_extension("a.PFORGE")).is_equal("a.PFORGE")
	assert_str(MainScreen.with_extension("a.png")).is_equal("a.png.pforge")


func _key(keycode: Key, command: bool = false, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.command_or_control_autoremap = command
	event.shift_pressed = shift
	return event
