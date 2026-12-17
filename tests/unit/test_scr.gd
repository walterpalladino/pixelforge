extends GdUnitTestSuite
## M7-09: ZX Spectrum .scr screen files, 6,912 bytes: a 6,144-byte bitmap in the
## machine's row order (1 = ink) and 768 attribute bytes (FLASH, BRIGHT, paper,
## ink). File > Import Picture opens them as Spectrum documents keeping every
## cell's ink and paper; File > Export for Target writes them.

const BLACK: int = 0
const BLUE: int = 1
const RED: int = 2
const WHITE: int = 7

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("scr")
	_folder = create_temp_dir("scr_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _save(bytes: PackedByteArray, file_name: String) -> String:
	var path: String = _path(file_name)
	assert_str(PictureFile.save_bytes(bytes, path)).is_empty()
	return path


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	return session


## A screen of random pixels and attributes, every cell with an ink and paper of
## different colours (a cell whose ink and paper are the same keeps no bitmap).
func _random_screen(seed_value: int) -> PackedByteArray:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ScrFormat.FILE_SIZE)
	for at: int in ScrFormat.BITMAP_SIZE:
		bytes[at] = random.randi_range(0, 255)
	for at: int in ScrFormat.ATTRIBUTES_SIZE:
		var ink: int = random.randi_range(0, 7)
		var paper: int = (ink + random.randi_range(1, 7)) % 8
		bytes[ScrFormat.BITMAP_SIZE + at] = ink | paper << 3 | random.randi_range(0, 3) << 6
	return bytes


func _format() -> ScrFormat:
	return TargetProfiles.find(ZxSpectrumProfile.ID).exporters_for(&"screen")[0] as ScrFormat


func _mode() -> TargetMode:
	return TargetProfiles.find(ZxSpectrumProfile.ID).get_mode(&"screen")


# The format ---------------------------------------------------------------------------

func test_the_spectrum_has_its_screen_format() -> void:
	var format: ScrFormat = _format()
	assert_str(format.extension).is_equal("scr")
	assert_str(format.filter()).is_equal("*.scr ; ZX Spectrum screen")
	assert_bool(format.can_read()).is_true()
	assert_bool(format.recognizes(PackedByteArray([1]), "scr")).is_true()
	assert_bool(format.recognizes(PackedByteArray([1]), "png")).is_false()


func test_rows_sit_in_the_machine_s_order() -> void:
	assert_int(ScrFormat.bitmap_address(0, 0)).is_equal(0)
	assert_int(ScrFormat.bitmap_address(1, 0)).is_equal(256)
	assert_int(ScrFormat.bitmap_address(8, 0)).is_equal(32)
	assert_int(ScrFormat.bitmap_address(63, 5)).is_equal(7 * 256 + 7 * 32 + 5)
	assert_int(ScrFormat.bitmap_address(64, 0)).is_equal(2048)
	assert_int(ScrFormat.bitmap_address(191, 31)).is_equal(6143)


func test_a_screen_is_read_into_pixels_and_cells() -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ScrFormat.FILE_SIZE)
	# Cell (0, 0): FLASH, BRIGHT, paper blue, ink red; its top row starts with ink.
	bytes[ScrFormat.BITMAP_SIZE] = 0x80 | 0x40 | BLUE << 3 | RED
	bytes[0] = 0b1000_0001
	# Cell (1, 1): paper white, ink black; row 9 is byte 256 + 32 + 1.
	bytes[ScrFormat.BITMAP_SIZE + 33] = WHITE << 3 | BLACK
	bytes[256 + 32 + 1] = 0xFF
	var read: TargetImport = _format().read(bytes)
	assert_bool(read.is_ok()).is_true()
	assert_object(read.pixels.get_size()).is_equal(Vector2i(256, 192))
	assert_int(IndexImage.get_index(read.pixels, 0, 0)).is_equal(RED + 8)
	assert_int(IndexImage.get_index(read.pixels, 1, 0)).is_equal(BLUE + 8)
	assert_int(IndexImage.get_index(read.pixels, 7, 0)).is_equal(RED + 8)
	assert_int(IndexImage.get_coverage(read.pixels, 1, 0)).is_equal(IndexImage.OPAQUE)
	assert_int(IndexImage.get_index(read.pixels, 12, 9)).is_equal(BLACK)
	assert_int(IndexImage.get_index(read.pixels, 12, 10)).is_equal(WHITE)
	assert_array(Array(read.cells.colors_at(Vector2i(0, 0)))).contains_exactly([RED + 8, BLUE + 8])
	assert_int(read.cells.flags_at(Vector2i(0, 0))).is_equal(TargetCells.FLAG_FLASH)
	assert_array(Array(read.cells.colors_at(Vector2i(8, 8)))).contains_exactly([BLACK, WHITE])
	assert_int(read.cells.flags_at(Vector2i(8, 8))).is_equal(0)


func test_a_file_of_another_size_is_refused() -> void:
	var read: TargetImport = _format().read(PackedByteArray([1, 2, 3]))
	assert_bool(read.is_ok()).is_false()
	assert_str(read.error).contains("6,912 bytes").contains("has 3")


# Round trips ----------------------------------------------------------------------------

func test_a_screen_comes_back_byte_for_byte() -> void:
	for seed_value: int in [1, 2, 3]:
		var bytes: PackedByteArray = _random_screen(seed_value)
		var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(session.import_picture(_save(bytes, "random.scr"))).is_empty()
		assert_str(session.export_target(_path("again.scr"))).is_empty()
		var again: PackedByteArray = FileAccess.get_file_as_bytes(_path("again.scr"))
		assert_int(again.size()).is_equal(ScrFormat.FILE_SIZE)
		var first_difference: int = -1
		for at: int in bytes.size():
			if first_difference < 0 and bytes[at] != again[at]:
				first_difference = at
		assert_int(first_difference).override_failure_message("seed %d" % seed_value).is_equal(-1)


func test_a_cell_all_paper_keeps_its_ink_and_flash() -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ScrFormat.FILE_SIZE)
	bytes[ScrFormat.BITMAP_SIZE] = 0x80 | WHITE << 3 | RED
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.import_picture(_save(bytes, "paper.scr"))).is_empty()
	assert_bool(session.is_flashing(Vector2i(0, 0))).is_true()
	assert_array(Array(session.attributes_at(Vector2i(3, 3)))).contains_exactly([RED, WHITE, 0, 1])
	assert_str(session.export_target(_path("paper_again.scr"))).is_empty()
	assert_int(FileAccess.get_file_as_bytes(_path("paper_again.scr"))[ScrFormat.BITMAP_SIZE]).is_equal(0x80 | WHITE << 3 | RED)


func test_a_drawn_picture_is_written_and_read_back() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	for y: int in 192:
		for x: int in 256:
			layer.set_pixel(x, y, WHITE if (x * 7 + y * 3) % 5 > 1 else BLUE)
	layer.mark_changed(Rect2i(0, 0, 256, 192))
	assert_str(session.set_flash(Rect2i(40, 40, 1, 1), true)).is_empty()
	assert_str(session.export_target(_path("drawn"))).is_empty()
	assert_bool(FileAccess.file_exists(_path("drawn"))).is_true()
	var read: TargetImport = _format().read(FileAccess.get_file_as_bytes(_path("drawn")))
	assert_bool(read.is_ok()).is_true()
	assert_object(read.pixels.get_data()).is_equal(layer.get_image().get_data())
	assert_int(read.cells.flags_at(Vector2i(40, 40))).is_equal(TargetCells.FLAG_FLASH)
	# Cells nobody gave an ink: the colour most pixels show is the paper.
	assert_array(Array(read.cells.colors_at(Vector2i(0, 0)))).contains_exactly([BLUE, WHITE])


func test_an_imported_screen_is_a_spectrum_document() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.import_picture(_save(_random_screen(9), "game.scr"))).is_empty()
	var document: Document = session.document
	assert_str(TargetCheck.target_text(document)).is_equal("zx_spectrum / screen / screen")
	assert_object(document.size).is_equal(Vector2i(256, 192))
	assert_bool(document.get_palette().locked).is_true()
	assert_str(document.get_layer(0).name).is_equal("game")
	assert_bool(document.dirty).is_false()
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()


# Refusals ---------------------------------------------------------------------------------

func test_a_picture_breaking_the_limits_is_not_written() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	layer.set_pixel(0, 0, RED)
	layer.set_pixel(1, 0, BLUE)
	layer.mark_changed(Rect2i(0, 0, 2, 1))
	assert_str(session.export_target(_path("broken.scr"))).contains("1 cell breaks").contains("Fix Clashes")
	assert_bool(FileAccess.file_exists(_path("broken.scr"))).is_false()
	var small: AttributePicture = AttributePicture.new(IndexImage.create(Vector2i(16, 16)), 0)
	assert_str(_format().problems(small, _mode())[0]).contains("256×192")
	var plain: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(plain.export_target(_path("plain.scr"))).contains("no file format")


# Interface ----------------------------------------------------------------------------------

func test_the_file_menu_exports_for_the_target() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	var file: PopupMenu = screen.find_child("File", true, false) as PopupMenu
	var at: int = file.get_item_index(MainScreen.FileItem.EXPORT_TARGET)
	assert_str(file.get_item_text(at)).is_equal("Export for Target…")
	file.about_to_popup.emit()
	assert_bool(file.is_item_disabled(at)).is_true()
	assert_str(screen.session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen")).is_empty()
	file.about_to_popup.emit()
	assert_bool(file.is_item_disabled(at)).is_false()
	assert_array(Array(screen.target_filters())).contains_exactly(["*.scr ; ZX Spectrum screen"])
	screen.run_file_item(MainScreen.FileItem.EXPORT_TARGET)
	assert_str(screen.export_to(_path("menu"))).is_empty()
	assert_int(FileAccess.get_file_as_bytes(_path("menu.scr")).size()).is_equal(ScrFormat.FILE_SIZE)


func test_import_lists_screen_files() -> void:
	var filters: PackedStringArray = PictureImport.import_filters()
	assert_str(filters[0]).contains("*.png").contains("*.scr")
	assert_array(Array(filters)).contains(["*.scr ; ZX Spectrum screen"])
