extends GdUnitTestSuite
## M7-11: the C64 multicolour bitmap. 160×200 double-wide pixels in 4×8 cells of
## three free colours (screen RAM high and low nibbles, colour RAM) beside one
## background colour for the whole picture (the document's). Koala Painter files:
## load address $6000, bitmap, screen RAM, colour RAM, background; 10,003 bytes.

const BLACK: int = 0
const WHITE: int = 1
const RED: int = 2
const CYAN: int = 3
const PURPLE: int = 4
const GREEN: int = 5
const BLUE: int = 6
const YELLOW: int = 7

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("c64_multicolor")
	_folder = create_temp_dir("c64_multicolor_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _save(bytes: PackedByteArray, file_name: String) -> String:
	var path: String = _path(file_name)
	assert_str(PictureFile.save_bytes(bytes, path)).is_empty()
	return path


func _mode() -> TargetMode:
	return TargetProfiles.find(C64Profile.ID).get_mode(&"multicolor")


func _format() -> KoalaFormat:
	return TargetProfiles.find(C64Profile.ID).exporters_for(&"multicolor")[0] as KoalaFormat


func _view() -> CellSlotsView:
	return _mode().attribute_views[0] as CellSlotsView


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(C64Profile.ID, &"multicolor", &"screen")).is_empty()
	return session


func _paint(layer: Layer, rect: Rect2i, index: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			layer.set_pixel(x, y, index)
	layer.mark_changed(rect)


func _picture(fill: int) -> Image:
	var picture: Image = Image.create_empty(8, 8, false, IndexImage.FORMAT)
	picture.fill(IndexImage.encode(fill, IndexImage.OPAQUE))
	return picture


func _put(picture: Image, rect: Rect2i, index: int) -> void:
	picture.fill_rect(rect, IndexImage.encode(index, IndexImage.OPAQUE))


func _shown(picture: Image, background: int, cells: TargetCells = null) -> AttributePicture:
	var kept: TargetCells = cells if cells != null else TargetCells.make(picture.get_size(), Vector2i(4, 8), 3)
	return AttributePicture.new(picture, background, BuiltinPalettes.make(&"c64_pepto").get_colors(), kept)


## A Koala file of random pixels: each cell's three colours differ from each other
## and from the background, and the colour RAM's upper nibbles are clear.
func _random_file(seed_value: int) -> PackedByteArray:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(KoalaFormat.FILE_SIZE)
	bytes[1] = 0x60
	var background: int = random.randi_range(0, 15)
	bytes[KoalaFormat.BACKGROUND_AT] = background
	for at: int in KoalaFormat.BITMAP_SIZE:
		bytes[2 + at] = random.randi_range(0, 255)
	for at: int in KoalaFormat.SCREEN_SIZE:
		var colours: Array[int] = []
		while colours.size() < 3:
			var colour: int = random.randi_range(0, 15)
			if colour != background and not colours.has(colour):
				colours.append(colour)
		bytes[KoalaFormat.SCREEN_AT + at] = colours[0] << 4 | colours[1]
		bytes[KoalaFormat.COLOUR_AT + at] = colours[2]
	return bytes


# The mode -------------------------------------------------------------------------------

func test_the_multicolour_mode() -> void:
	var profile: TargetProfile = TargetProfiles.find(C64Profile.ID)
	var mode: TargetMode = _mode()
	var screen: TargetScreen = mode.get_screen(&"screen")
	assert_object(screen.size).is_equal(Vector2i(160, 200))
	assert_float(screen.pixel_aspect).is_equal_approx(1.87, 0.001)
	assert_str(profile.describe(mode, screen)).is_equal("C64, Multicolour Bitmap")
	assert_object(mode.attribute_cell).is_equal(Vector2i(4, 8))
	assert_int(mode.kept_colors).is_equal(3)
	assert_array(Array(mode.palette_problems(BuiltinPalettes.make(&"c64_colodore")))).is_empty()
	assert_str(_view().name).is_equal("Screen & Colour RAM")
	assert_array(_view().fields().map(func(field: AttributeField) -> String: return field.name)) \
		.contains_exactly(["Screen hi", "Screen lo", "Colour RAM"])


func test_cells_hold_three_colours_and_the_background() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 1, 1), RED)
	_paint(layer, Rect2i(1, 0, 1, 1), CYAN)
	_paint(layer, Rect2i(2, 0, 1, 1), PURPLE)
	# Three colours and the background (black) are allowed.
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()
	_paint(layer, Rect2i(3, 0, 1, 1), GREEN)
	var clashes: Array[TargetClash] = TargetCheck.clashes(document, _mode())
	assert_int(clashes.size()).is_equal(1)
	assert_str(clashes[0].message).contains("3 allowed")
	# With green as the background, the cell is right again.
	document.background_index = GREEN
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()


# The view -------------------------------------------------------------------------------

func test_slots_come_from_the_kept_colours() -> void:
	var view: CellSlotsView = _view()
	var picture: Image = _picture(BLACK)
	_put(picture, Rect2i(0, 0, 4, 3), RED)
	_put(picture, Rect2i(0, 3, 2, 1), CYAN)
	# Nothing kept: the colours most used first, the background left out.
	assert_array(Array(view.slots_of(_shown(picture, BLACK), Rect2i(0, 0, 4, 8)))).contains_exactly([RED, CYAN, -1])
	assert_str(view.describe(_shown(picture, BLACK), Vector2i.ZERO)).is_equal("Screen hi 2, Screen lo 3, Colour RAM -")
	# Kept colours keep their slots, and the one no pixel shows.
	var cells: TargetCells = TargetCells.make(Vector2i(8, 8), Vector2i(4, 8), 3)
	cells.set_colors(0, PackedInt32Array([YELLOW, RED, CYAN]))
	assert_array(Array(view.slots_of(_shown(picture, BLACK, cells), Rect2i(0, 0, 4, 8)))) \
		.contains_exactly([YELLOW, RED, CYAN])
	# A new colour takes the slot of a kept one that went.
	_put(picture, Rect2i(0, 3, 2, 1), GREEN)
	assert_array(Array(view.slots_of(_shown(picture, BLACK, cells), Rect2i(0, 0, 4, 8)))) \
		.contains_exactly([GREEN, RED, CYAN])


func test_painting_a_slot_recolours_its_pixels() -> void:
	var view: CellSlotsView = _view()
	var picture: Image = _picture(BLACK)
	_put(picture, Rect2i(0, 0, 4, 3), RED)
	_put(picture, Rect2i(0, 3, 2, 1), CYAN)
	var shown: AttributePicture = _shown(picture, BLACK)
	assert_bool(view.set_value(shown, Vector2i.ZERO, 1, BLUE)).is_true()
	assert_int(shown.index_at(0, 3)).is_equal(BLUE)
	assert_int(shown.index_at(0, 0)).is_equal(RED)
	# The background stays.
	assert_int(shown.index_at(3, 7)).is_equal(BLACK)
	assert_array(Array(shown.cells.colors_at(Vector2i.ZERO))).contains_exactly([RED, BLUE, -1])
	# A slot no pixel shows is kept for later.
	assert_bool(view.set_value(shown, Vector2i.ZERO, 2, YELLOW)).is_true()
	assert_array(Array(view.values(shown, Vector2i.ZERO))).contains_exactly([RED, BLUE, YELLOW])
	var into: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	view.render(shown, Rect2i(0, 0, 4, 8), into)
	# Bands: background, then each slot.
	assert_object(into.get_pixel(0, 0)).is_equal(shown.color_of(BLACK))
	assert_object(into.get_pixel(0, 2)).is_equal(shown.color_of(RED))
	assert_object(into.get_pixel(0, 7)).is_equal(shown.color_of(YELLOW))


func test_the_attribute_tool_paints_the_first_two_slots() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 4, 2), RED)
	_paint(layer, Rect2i(0, 2, 4, 2), CYAN)
	session.document.primary_index = WHITE
	session.document.secondary_index = BLUE
	assert_bool(session.tools.select(&"attribute")).is_true()
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.release(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_int(layer.get_index(0, 0)).is_equal(WHITE)
	assert_int(layer.get_index(0, 2)).is_equal(BLUE)
	assert_array(Array(session.attributes_at(Vector2i(0, 0)))).contains_exactly([WHITE, BLUE, -1])


func test_a_picture_converts_without_clashes() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(64, 40)))
	var layer: Layer = session.get_active_layer()
	for y: int in 40:
		for x: int in 64:
			layer.set_pixel(x, y, (x / 3 + y / 5) % 16)
	layer.mark_changed(Rect2i(0, 0, 64, 40))
	assert_str(session.convert_to_target(C64Profile.ID, &"multicolor", &"screen", TargetConvert.Fit.STRETCH,
		true)).is_empty()
	assert_object(session.document.size).is_equal(Vector2i(160, 200))
	assert_float(session.document.pixel_aspect).is_equal_approx(1.87, 0.001)
	assert_array(TargetCheck.clashes(session.document, _mode())).is_empty()


# Koala ------------------------------------------------------------------------------------

func test_the_format_is_the_c64_s() -> void:
	var format: KoalaFormat = _format()
	assert_str(format.filter()).is_equal("*.koa ; Koala Painter")
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x60]), "koa")).is_true()
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x60]), "kla")).is_true()
	assert_bool(format.recognizes(PackedByteArray([0x00, 0x20]), "koa")).is_false()
	assert_int(KoalaFormat.FILE_SIZE).is_equal(10003)
	assert_int(KoalaFormat.bitmap_address(39, 24, 7)).is_equal(8001)
	assert_array(TargetProfiles.find(C64Profile.ID).exporters_for(&"hires").map(
		func(exporter: TargetExporter) -> String: return exporter.name)).contains_exactly(["Art Studio hires"])


func test_a_file_is_read_into_pixels_cells_and_background() -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(KoalaFormat.FILE_SIZE)
	bytes[1] = 0x60
	bytes[KoalaFormat.BACKGROUND_AT] = BLUE
	# Cell (1, 0): screen RAM red / cyan, colour RAM yellow; top row 00 01 10 11.
	bytes[KoalaFormat.SCREEN_AT + 1] = RED << 4 | CYAN
	bytes[KoalaFormat.COLOUR_AT + 1] = 0xF0 | YELLOW
	bytes[KoalaFormat.bitmap_address(1, 0, 0)] = 0b00_01_10_11
	var read: TargetImport = _format().read(bytes)
	assert_bool(read.is_ok()).is_true()
	assert_int(read.background).is_equal(BLUE)
	assert_object(read.pixels.get_size()).is_equal(Vector2i(160, 200))
	assert_int(IndexImage.get_index(read.pixels, 4, 0)).is_equal(BLUE)
	assert_int(IndexImage.get_index(read.pixels, 5, 0)).is_equal(RED)
	assert_int(IndexImage.get_index(read.pixels, 6, 0)).is_equal(CYAN)
	assert_int(IndexImage.get_index(read.pixels, 7, 0)).is_equal(YELLOW)
	assert_array(Array(read.cells.colors_at(Vector2i(4, 0)))).contains_exactly([RED, CYAN, YELLOW])
	assert_str(_format().read(PackedByteArray([0, 0x60])).error).contains("10003")
	var elsewhere: PackedByteArray = bytes.duplicate()
	elsewhere[1] = 0x20
	assert_str(_format().read(elsewhere).error).contains("$6000")


func test_a_file_comes_back_byte_for_byte() -> void:
	for seed_value: int in [6, 7]:
		var bytes: PackedByteArray = _random_file(seed_value)
		var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(session.import_picture(_save(bytes, "random.koa"))).is_empty()
		var document: Document = session.document
		assert_str(TargetCheck.target_text(document)).is_equal("c64 / multicolor / screen")
		assert_int(document.background_index).is_equal(bytes[KoalaFormat.BACKGROUND_AT])
		assert_bool(document.dirty).is_false()
		assert_array(TargetCheck.clashes(document, _mode())).is_empty()
		assert_str(session.export_target(_path("again.koa"))).is_empty()
		var again: PackedByteArray = FileAccess.get_file_as_bytes(_path("again.koa"))
		assert_int(again.size()).is_equal(KoalaFormat.FILE_SIZE)
		var first_difference: int = -1
		for at: int in bytes.size():
			if first_difference < 0 and bytes[at] != again[at]:
				first_difference = at
		assert_int(first_difference).override_failure_message("seed %d" % seed_value).is_equal(-1)


func test_a_drawn_picture_is_written_and_read_back() -> void:
	var session: EditorSession = _session()
	session.document.background_index = BLUE
	var layer: Layer = session.get_active_layer()
	var colours: PackedInt32Array = PackedInt32Array([BLUE, WHITE, RED, YELLOW])
	for y: int in 200:
		for x: int in 160:
			layer.set_pixel(x, y, colours[(x + y * 3) % 4])
	layer.mark_changed(Rect2i(0, 0, 160, 200))
	assert_str(session.export_target(_path("drawn.koa"))).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_path("drawn.koa"))
	assert_int(bytes[0] | bytes[1] << 8).is_equal(0x6000)
	assert_int(bytes[KoalaFormat.BACKGROUND_AT]).is_equal(BLUE)
	var read: TargetImport = _format().read(bytes)
	assert_object(read.pixels.get_data()).is_equal(layer.get_image().get_data())


func test_a_picture_breaking_the_limits_is_not_written() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 1, 1), RED)
	_paint(layer, Rect2i(1, 0, 1, 1), CYAN)
	_paint(layer, Rect2i(2, 0, 1, 1), PURPLE)
	_paint(layer, Rect2i(3, 0, 1, 1), GREEN)
	assert_str(session.export_target(_path("broken.koa"))).contains("1 cell breaks the C64's limits")
	assert_bool(FileAccess.file_exists(_path("broken.koa"))).is_false()


func test_the_menus_offer_multicolour() -> void:
	assert_str(PictureImport.import_filters()[0]).contains("*.koa")
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	assert_str(screen.session.new_target_document(C64Profile.ID, &"multicolor", &"screen")).is_empty()
	assert_array(Array(screen.target_filters())).contains_exactly(["*.koa ; Koala Painter"])
	(screen.find_child("Image", true, false) as PopupMenu).about_to_popup.emit()
	var target: PopupMenu = screen.find_child("Target", true, false) as PopupMenu
	var texts: Array[String] = []
	for at: int in target.item_count:
		texts.append(target.get_item_text(at))
	assert_array(texts).contains(["C64, Multicolour Bitmap — 160×200"])


func test_the_primary_colour_becomes_the_background() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	var session: EditorSession = screen.session
	assert_str(session.new_target_document(C64Profile.ID, &"multicolor", &"screen")).is_empty()
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 1, 1), RED)
	_paint(layer, Rect2i(1, 0, 1, 1), CYAN)
	_paint(layer, Rect2i(2, 0, 1, 1), PURPLE)
	_paint(layer, Rect2i(3, 0, 1, 1), GREEN)
	assert_int(TargetCheck.clashes(session.document, _mode()).size()).is_equal(1)
	session.document.primary_index = GREEN
	var palette: PopupMenu = screen.find_child("Palette", true, false) as PopupMenu
	assert_str(palette.get_item_text(palette.get_item_index(MainScreen.PaletteItem.BACKGROUND))) \
		.is_equal("Use Primary as Background")
	screen.run_palette_item(MainScreen.PaletteItem.BACKGROUND)
	assert_int(session.document.background_index).is_equal(GREEN)
	assert_array(TargetCheck.clashes(session.document, _mode())).is_empty()
	assert_bool(session.undo()).is_true()
	assert_int(session.document.background_index).is_equal(BLACK)
	assert_str(session.set_background(99)).contains("not in the palette")
