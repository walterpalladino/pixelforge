extends GdUnitTestSuite
## M7-10: the C64 hires bitmap. 320×200, 8×8 cells of 2 of the machine's 16
## colours (screen RAM: foreground for 1 bits, background for 0 bits), in the
## Pepto colours or the Colodore ones. Art Studio files: load address $2000,
## bitmap cell by cell, screen RAM, border, 9,009 bytes.

const BLACK: int = 0
const WHITE: int = 1
const RED: int = 2
const CYAN: int = 3
const BLUE: int = 6
const LIGHT_BLUE: int = 14

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("c64")
	_folder = create_temp_dir("c64_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _save(bytes: PackedByteArray, file_name: String) -> String:
	var path: String = _path(file_name)
	assert_str(PictureFile.save_bytes(bytes, path)).is_empty()
	return path


func _profile() -> TargetProfile:
	return TargetProfiles.find(C64Profile.ID)


func _mode() -> TargetMode:
	return _profile().get_mode(&"hires")


func _format() -> ArtStudioFormat:
	return _profile().exporters_for(&"hires")[0] as ArtStudioFormat


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(C64Profile.ID, &"hires", &"screen")).is_empty()
	return session


func _paint(layer: Layer, rect: Rect2i, index: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			layer.set_pixel(x, y, index)
	layer.mark_changed(rect)


## An Art Studio file of random pixels, every cell with two different colours.
func _random_file(seed_value: int) -> PackedByteArray:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ArtStudioFormat.FILE_SIZE)
	bytes[0] = 0x00
	bytes[1] = 0x20
	for at: int in ArtStudioFormat.BITMAP_SIZE:
		bytes[2 + at] = random.randi_range(0, 255)
	for at: int in ArtStudioFormat.SCREEN_SIZE:
		var foreground: int = random.randi_range(0, 15)
		var background: int = (foreground + random.randi_range(1, 15)) % 16
		bytes[2 + ArtStudioFormat.BITMAP_SIZE + at] = foreground << 4 | background
	return bytes


# The profile --------------------------------------------------------------------------

func test_the_c64_is_built_in() -> void:
	var profile: TargetProfile = _profile()
	assert_object(profile).is_not_null()
	assert_str(profile.name).is_equal("C64")
	var mode: TargetMode = _mode()
	var screen: TargetScreen = mode.get_screen(&"screen")
	assert_object(screen.size).is_equal(Vector2i(320, 200))
	assert_float(screen.pixel_aspect).is_equal_approx(0.94, 0.001)
	assert_str(profile.describe(mode, screen)).is_equal("C64, Hires Bitmap")
	assert_object(mode.attribute_cell).is_equal(Vector2i(8, 8))
	assert_int(mode.kept_colors).is_equal(2)
	assert_bool(mode.flash).is_false()
	assert_str(String(mode.attribute_views[0].id)).is_equal("screen_ram")
	assert_array(mode.attribute_views[0].fields().map(func(field: AttributeField) -> String: return field.name)) \
		.contains_exactly(["Foreground", "Background"])


func test_pepto_and_colodore_both_suit() -> void:
	var mode: TargetMode = _mode()
	var pepto: Palette = BuiltinPalettes.make(&"c64_pepto")
	var colodore: Palette = BuiltinPalettes.make(&"c64_colodore")
	assert_array(Array(mode.palette_problems(pepto))).is_empty()
	assert_array(Array(mode.palette_problems(colodore))).is_empty()
	assert_array(Array(mode.palette_problems(BuiltinPalettes.make(&"zx_spectrum")))).is_not_empty()
	# A document keeps the measurement it has; any other palette becomes Pepto.
	assert_object(mode.fitted_palette(colodore).get_colors()).is_equal(colodore.get_colors())
	assert_bool(mode.fitted_palette(colodore).locked).is_true()
	assert_object(mode.fitted_palette(Palette.grayscale(16)).get_colors()).is_equal(pepto.get_colors())
	assert_object(mode.starting_palette().get_colors()).is_equal(pepto.get_colors())


func test_a_new_document_suits_and_cells_hold_two_colours() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	assert_object(document.size).is_equal(Vector2i(320, 200))
	assert_array(Array(TargetCheck.problems(document))).is_empty()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 1, 1), RED)
	_paint(layer, Rect2i(1, 0, 1, 1), CYAN)
	var clashes: Array[TargetClash] = TargetCheck.clashes(document, _mode())
	assert_int(clashes.size()).is_equal(1)
	assert_str(clashes[0].message).is_equal("Cell: 3 colours, 2 allowed.")
	# Fix Clashes mends it.
	assert_str(session.fix_clashes()).is_empty()
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()


func test_the_attribute_tool_paints_screen_ram_colours() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 16, 8), BLUE)
	_paint(layer, Rect2i(1, 1, 2, 2), WHITE)
	session.document.primary_index = RED
	session.document.secondary_index = LIGHT_BLUE
	assert_bool(session.tools.select(&"attribute")).is_true()
	assert_str(session.describe_attributes(Vector2i(1, 1))).is_equal("Foreground 1, Background 6")
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.drag(Vector2i(12, 1))
	session.release(Vector2i(12, 1), Tool.Ink.PRIMARY)
	assert_int(layer.get_index(1, 1)).is_equal(RED)
	assert_int(layer.get_index(0, 0)).is_equal(LIGHT_BLUE)
	assert_int(layer.get_index(12, 5)).is_equal(LIGHT_BLUE)
	assert_array(Array(session.attributes_at(Vector2i(12, 5)))).contains_exactly([RED, LIGHT_BLUE])


func test_a_picture_converts_without_clashes() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(64, 40)))
	var layer: Layer = session.get_active_layer()
	for y: int in 40:
		for x: int in 64:
			layer.set_pixel(x, y, (x / 3 + y / 5) % 16)
	layer.mark_changed(Rect2i(0, 0, 64, 40))
	assert_str(session.convert_to_target(C64Profile.ID, &"hires", &"screen", TargetConvert.Fit.STRETCH, true)).is_empty()
	assert_object(session.document.size).is_equal(Vector2i(320, 200))
	assert_array(TargetCheck.clashes(session.document, _mode())).is_empty()


# Art Studio -----------------------------------------------------------------------------

func test_the_format_is_the_c64_s() -> void:
	var format: ArtStudioFormat = _format()
	assert_str(format.filter()).is_equal("*.art ; Art Studio hires")
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x20]), "art")).is_true()
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x20]), "aas")).is_true()
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x40]), "art")).is_false()
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x20]), "png")).is_false()
	assert_int(ArtStudioFormat.bitmap_address(0, 0, 0)).is_equal(2)
	assert_int(ArtStudioFormat.bitmap_address(1, 0, 3)).is_equal(2 + 8 + 3)
	assert_int(ArtStudioFormat.bitmap_address(39, 24, 7)).is_equal(8001)


func test_a_file_is_read_into_pixels_and_cells() -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ArtStudioFormat.SMALLEST)
	bytes[1] = 0x20
	# Cell (1, 0): foreground red, background white; its top row starts with a 1.
	bytes[2 + ArtStudioFormat.BITMAP_SIZE + 1] = RED << 4 | WHITE
	bytes[ArtStudioFormat.bitmap_address(1, 0, 0)] = 0b1000_0001
	var read: TargetImport = _format().read(bytes)
	assert_bool(read.is_ok()).is_true()
	assert_int(IndexImage.get_index(read.pixels, 8, 0)).is_equal(RED)
	assert_int(IndexImage.get_index(read.pixels, 9, 0)).is_equal(WHITE)
	assert_int(IndexImage.get_index(read.pixels, 15, 0)).is_equal(RED)
	assert_int(IndexImage.get_index(read.pixels, 8, 1)).is_equal(WHITE)
	assert_array(Array(read.cells.colors_at(Vector2i(8, 0)))).contains_exactly([RED, WHITE])
	assert_bool(_format().read(PackedByteArray([0, 0x20, 1])).is_ok()).is_false()
	var elsewhere: PackedByteArray = bytes.duplicate()
	elsewhere[1] = 0x40
	assert_str(_format().read(elsewhere).error).contains("$2000")


func test_a_file_comes_back_byte_for_byte() -> void:
	for seed_value: int in [4, 5]:
		var bytes: PackedByteArray = _random_file(seed_value)
		var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(session.import_picture(_save(bytes, "random.art"))).is_empty()
		assert_str(TargetCheck.target_text(session.document)).is_equal("c64 / hires / screen")
		assert_bool(session.document.get_palette().locked).is_true()
		assert_str(session.export_target(_path("again.art"))).is_empty()
		var again: PackedByteArray = FileAccess.get_file_as_bytes(_path("again.art"))
		assert_int(again.size()).is_equal(ArtStudioFormat.FILE_SIZE)
		assert_object(again.slice(0, ArtStudioFormat.SMALLEST)).is_equal(bytes.slice(0, ArtStudioFormat.SMALLEST))


func test_a_drawn_picture_is_written_and_read_back() -> void:
	var session: EditorSession = _session()
	session.document.background_index = LIGHT_BLUE
	var layer: Layer = session.get_active_layer()
	for y: int in 200:
		for x: int in 320:
			layer.set_pixel(x, y, CYAN if (x * 5 + y * 3) % 7 > 2 else BLACK)
	layer.mark_changed(Rect2i(0, 0, 320, 200))
	assert_str(session.export_target(_path("drawn.art"))).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_path("drawn.art"))
	assert_int(bytes[0] | bytes[1] << 8).is_equal(0x2000)
	assert_int(bytes[ArtStudioFormat.BORDER_AT]).is_equal(LIGHT_BLUE)
	var read: TargetImport = _format().read(bytes)
	assert_object(read.pixels.get_data()).is_equal(layer.get_image().get_data())
	# Nobody gave the cells colours: the colour most pixels show is the background.
	assert_array(Array(read.cells.colors_at(Vector2i(0, 0)))).contains_exactly([BLACK, CYAN])


func test_a_picture_breaking_the_limits_is_not_written() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 1, 1), RED)
	_paint(layer, Rect2i(1, 0, 1, 1), CYAN)
	assert_str(session.export_target(_path("broken.art"))).contains("1 cell breaks the C64's limits")
	assert_bool(FileAccess.file_exists(_path("broken.art"))).is_false()


func test_the_menus_offer_the_c64() -> void:
	assert_str(PictureImport.import_filters()[0]).contains("*.art")
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	assert_str(screen.session.new_target_document(C64Profile.ID, &"hires", &"screen")).is_empty()
	assert_array(Array(screen.target_filters())).contains_exactly(["*.art ; Art Studio hires"])
	(screen.find_child("Image", true, false) as PopupMenu).about_to_popup.emit()
	var target: PopupMenu = screen.find_child("Target", true, false) as PopupMenu
	var texts: Array[String] = []
	for at: int in target.item_count:
		texts.append(target.get_item_text(at))
	assert_array(texts).contains(["C64, Hires Bitmap — 320×200"])
