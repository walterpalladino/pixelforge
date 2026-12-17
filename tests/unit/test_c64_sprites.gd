extends GdUnitTestSuite
## M7-12: C64 sprites. Sheets of 1, 8, 32 or 64 sprites, 8 to a row: hires
## sprites 24×21 of one colour each; multicolour sprites 12×21 double-wide of one
## colour each and two multicolours shared by every sprite. Clear pixels and the
## background colour are transparent. SpritePad files (1.8: 3 colour bytes, then
## 64-byte sprites; "SPD" versions read) and raw 64-byte blocks.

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
	AppSettings.folder = create_temp_dir("c64_sprites")
	_folder = create_temp_dir("c64_sprites_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _save(bytes: PackedByteArray, file_name: String) -> String:
	var path: String = _path(file_name)
	assert_str(PictureFile.save_bytes(bytes, path)).is_empty()
	return path


func _mode(mode_id: StringName) -> TargetMode:
	return TargetProfiles.find(C64Profile.ID).get_mode(mode_id)


func _format() -> SpritePadFormat:
	return TargetProfiles.find(C64Profile.ID).exporters_for(C64Profile.SPRITE_MULTICOLOR)[0] as SpritePadFormat


func _view(mode_id: StringName) -> CellSlotsView:
	return _mode(mode_id).attribute_views[0] as CellSlotsView


func _session(mode_id: StringName, sprites: int) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(C64Profile.ID, mode_id, C64Profile.sheet_id(sprites))).is_empty()
	return session


func _paint(layer: Layer, rect: Rect2i, index: int) -> void:
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			layer.set_pixel(x, y, index)
	layer.mark_changed(rect)


## A multicolour sprite's top left pixels at `sprite` (0-7 across) of a sheet.
func _at(sprite: int, x: int = 0, y: int = 0) -> Rect2i:
	return Rect2i(sprite * 12 + x, y, 1, 1)


## A SpritePad 1.8 file of `count` random sprites: own colours differ from the
## background and the multicolours, and attribute bits 4-6 are clear.
func _random_file(seed_value: int, count: int, multicolor: bool) -> PackedByteArray:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var colours: Array[int] = []
	while colours.size() < 3:
		var colour: int = random.randi_range(0, 15)
		if not colours.has(colour):
			colours.append(colour)
	var bytes: PackedByteArray = PackedByteArray([colours[0], colours[1] if multicolor else 0,
		colours[2] if multicolor else 0])
	for _sprite: int in count:
		for _at: int in SpritePadFormat.DATA_BYTES:
			bytes.append(random.randi_range(0, 255))
		var own: int = colours[0]
		while colours.has(own):
			own = random.randi_range(0, 15)
		bytes.append(own | (SpritePadFormat.MULTICOLOR_FLAG if multicolor else 0))
	return bytes


# The modes ----------------------------------------------------------------------------------

func test_the_sprite_modes_and_sheets() -> void:
	var profile: TargetProfile = TargetProfiles.find(C64Profile.ID)
	var hires: TargetMode = _mode(C64Profile.SPRITE_HIRES)
	var multicolor: TargetMode = _mode(C64Profile.SPRITE_MULTICOLOR)
	assert_array(hires.screens.map(func(screen: TargetScreen) -> Vector2i: return screen.size)) \
		.contains_exactly([Vector2i(24, 21), Vector2i(192, 21), Vector2i(192, 84), Vector2i(192, 168)])
	assert_array(multicolor.screens.map(func(screen: TargetScreen) -> Vector2i: return screen.size)) \
		.contains_exactly([Vector2i(12, 21), Vector2i(96, 21), Vector2i(96, 84), Vector2i(96, 168)])
	assert_str(profile.describe(multicolor, multicolor.get_screen(&"sprites_8"))) \
		.is_equal("C64, Multicolour Sprites (8 sprites)")
	assert_str(profile.describe(hires, hires.get_screen(&"sprites_1"))).is_equal("C64, Hires Sprites (1 sprite)")
	assert_float(multicolor.screens[0].pixel_aspect).is_equal_approx(1.87, 0.001)
	assert_float(hires.screens[0].pixel_aspect).is_equal_approx(0.94, 0.001)
	assert_object(multicolor.attribute_cell).is_equal(Vector2i(12, 21))
	assert_int(multicolor.kept_colors).is_equal(3)
	assert_int(hires.kept_colors).is_equal(1)
	assert_array(_view(C64Profile.SPRITE_MULTICOLOR).fields().map(func(field: AttributeField) -> String: return field.name)) \
		.contains_exactly(["Sprite colour", "Multicolour 1", "Multicolour 2"])
	assert_array(profile.exporters_for(C64Profile.SPRITE_HIRES).map(
		func(exporter: TargetExporter) -> String: return exporter.name)).contains_exactly(["SpritePad", "Sprite blocks (raw)"])


func test_a_hires_sprite_has_one_colour() -> void:
	var session: EditorSession = _session(C64Profile.SPRITE_HIRES, 8)
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 3, 3), RED)
	_paint(layer, Rect2i(24, 0, 3, 3), CYAN)
	assert_array(TargetCheck.clashes(session.document, _mode(C64Profile.SPRITE_HIRES))).is_empty()
	_paint(layer, Rect2i(5, 5, 1, 1), CYAN)
	var clashes: Array[TargetClash] = TargetCheck.clashes(session.document, _mode(C64Profile.SPRITE_HIRES))
	assert_int(clashes.size()).is_equal(1)
	assert_object(clashes[0].rect).is_equal(Rect2i(0, 0, 24, 21))


func test_multicolour_sprites_share_two_colours() -> void:
	var session: EditorSession = _session(C64Profile.SPRITE_MULTICOLOR, 8)
	var mode: TargetMode = _mode(C64Profile.SPRITE_MULTICOLOR)
	var layer: Layer = session.get_active_layer()
	# Every sprite: white and yellow (shared) and one of its own.
	for sprite: int in 4:
		_paint(layer, _at(sprite, 0), WHITE)
		_paint(layer, _at(sprite, 1), YELLOW)
		_paint(layer, _at(sprite, 2), PackedInt32Array([RED, CYAN, PURPLE, GREEN])[sprite])
	assert_array(TargetCheck.clashes(session.document, mode)).is_empty()
	# A second colour of its own breaks one sprite.
	_paint(layer, _at(1, 3), BLUE)
	var clashes: Array[TargetClash] = TargetCheck.clashes(session.document, mode)
	assert_int(clashes.size()).is_equal(1)
	assert_object(clashes[0].rect).is_equal(Rect2i(12, 0, 12, 21))
	assert_str(clashes[0].message).is_equal("Sprite: 2 colours of its own, 1 allowed.")
	# Four colours in one sprite is too many even alone.
	var one: EditorSession = _session(C64Profile.SPRITE_MULTICOLOR, 1)
	for x: int in 4:
		_paint(one.get_active_layer(), _at(0, x), PackedInt32Array([WHITE, YELLOW, RED, CYAN])[x])
	assert_int(TargetCheck.clashes(one.document, mode).size()).is_equal(1)


func test_the_fix_keeps_the_shared_colours() -> void:
	var session: EditorSession = _session(C64Profile.SPRITE_MULTICOLOR, 8)
	var mode: TargetMode = _mode(C64Profile.SPRITE_MULTICOLOR)
	var layer: Layer = session.get_active_layer()
	for sprite: int in 3:
		_paint(layer, Rect2i(sprite * 12, 0, 4, 4), WHITE)
		_paint(layer, Rect2i(sprite * 12, 4, 4, 4), YELLOW)
		_paint(layer, Rect2i(sprite * 12, 8, 4, 4), RED)
	_paint(layer, Rect2i(12, 12, 1, 1), PURPLE)
	assert_int(TargetCheck.clashes(session.document, mode).size()).is_equal(1)
	assert_str(session.fix_clashes()).is_empty()
	assert_array(TargetCheck.clashes(session.document, mode)).is_empty()
	assert_int(layer.get_index(12, 0)).is_equal(WHITE)
	assert_int(layer.get_index(12, 4)).is_equal(YELLOW)


func test_strict_mode_judges_the_whole_sheet() -> void:
	var rule: SharedColorsRule = _mode(C64Profile.SPRITE_MULTICOLOR).rules[0] as SharedColorsRule
	var picture: Image = Image.create_empty(24, 21, false, IndexImage.FORMAT)
	picture.fill(IndexImage.encode(BLACK, IndexImage.OPAQUE))
	for sprite: int in 2:
		picture.set_pixel(sprite * 12, 0, IndexImage.encode(WHITE, IndexImage.OPAQUE))
		picture.set_pixel(sprite * 12 + 1, 0, IndexImage.encode(YELLOW, IndexImage.OPAQUE))
		picture.set_pixel(sprite * 12 + 2, 0, IndexImage.encode(RED if sprite == 0 else CYAN, IndexImage.OPAQUE))
	var shown: Callable = func(x: int, y: int) -> int: return IndexImage.get_index(picture, x, y)
	var judge: RuleJudge = rule.judge(shown, picture.get_size(), BLACK)
	# Shared colours and the sprite's own colour are free; more is refused.
	assert_str(judge.refusal(Vector2i(5, 5), WHITE)).is_empty()
	assert_str(judge.refusal(Vector2i(5, 5), RED)).is_empty()
	assert_str(judge.refusal(Vector2i(5, 5), GREEN)).is_equal("Sprite: 2 colours of its own, 1 allowed.")
	# Painting over the sprite's only own pixel swaps its colour.
	assert_str(judge.refusal(Vector2i(2, 0), GREEN)).is_empty()
	picture.set_pixel(5, 5, IndexImage.encode(RED, IndexImage.OPAQUE))
	judge.wrote(Vector2i(5, 5), BLACK, RED)
	assert_str(judge.refusal(Vector2i(2, 0), GREEN)).is_not_empty()
	# The judge agrees with checking a copy, over random writes.
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 12
	for _write: int in 400:
		var pixel: Vector2i = Vector2i(random.randi_range(0, 23), random.randi_range(0, 20))
		var index: int = PackedInt32Array([BLACK, WHITE, YELLOW, RED, CYAN, GREEN])[random.randi_range(0, 5)]
		var before: int = rule.check(picture, BLACK, Rect2i(0, 0, 24, 21)).size()
		var after_picture: Image = picture.duplicate() as Image
		after_picture.set_pixel(pixel.x, pixel.y, IndexImage.encode(index, IndexImage.OPAQUE))
		var after: int = rule.check(after_picture, BLACK, Rect2i(0, 0, 24, 21)).size()
		var cell_broken: bool = not rule.check(picture, BLACK, Rect2i(0, 0, 24, 21)).filter(
			func(clash: TargetClash) -> bool: return clash.rect.has_point(pixel)).is_empty()
		var refused: bool = not judge.refusal(pixel, index).is_empty()
		assert_bool(refused).override_failure_message("write %s %d" % [pixel, index]) \
			.is_equal(not cell_broken and after > before)
		if not refused:
			var old: int = IndexImage.get_index(picture, pixel.x, pixel.y)
			picture.set_pixel(pixel.x, pixel.y, IndexImage.encode(index, IndexImage.OPAQUE))
			judge.wrote(pixel, old, index)


# The view -------------------------------------------------------------------------------

func test_the_view_shows_the_shared_colours_in_every_sprite() -> void:
	var session: EditorSession = _session(C64Profile.SPRITE_MULTICOLOR, 8)
	var layer: Layer = session.get_active_layer()
	for sprite: int in 3:
		_paint(layer, Rect2i(sprite * 12, 0, 4, 4), WHITE)
		_paint(layer, Rect2i(sprite * 12, 4, 2, 2), YELLOW)
		_paint(layer, _at(sprite, 6, 6), PackedInt32Array([RED, CYAN, PURPLE])[sprite])
	assert_bool(session.tools.select(&"attribute")).is_true()
	# Most pixels first among the shared ones.
	assert_array(Array(session.attributes_at(Vector2i(13, 0)))).contains_exactly([CYAN, WHITE, YELLOW])
	assert_str(session.describe_attributes(Vector2i(13, 0))).is_equal("Sprite colour 3, Multicolour 1 1, Multicolour 2 7")
	# The shared colours cannot be painted; the sprite colour can.
	var view: CellSlotsView = _view(C64Profile.SPRITE_MULTICOLOR)
	assert_bool(view.can_edit(0)).is_true()
	assert_bool(view.can_edit(1)).is_false()
	session.document.primary_index = GREEN
	session.document.secondary_index = BLUE
	session.press(Vector2i(13, 0), Tool.Ink.PRIMARY)
	session.release(Vector2i(13, 0), Tool.Ink.PRIMARY)
	assert_int(layer.get_index(18, 6)).is_equal(GREEN)
	assert_int(layer.get_index(12, 0)).is_equal(WHITE)
	assert_array(Array(session.attributes_at(Vector2i(13, 0)))).contains_exactly([GREEN, WHITE, YELLOW])
	assert_array(TargetCheck.clashes(session.document, _mode(C64Profile.SPRITE_MULTICOLOR))).is_empty()


func test_a_picture_converts_to_sprites_without_clashes() -> void:
	for mode_id: StringName in [C64Profile.SPRITE_HIRES, C64Profile.SPRITE_MULTICOLOR]:
		var session: EditorSession = EditorSession.new(Document.create(Vector2i(64, 40)))
		var layer: Layer = session.get_active_layer()
		for y: int in 40:
			for x: int in 64:
				layer.set_pixel(x, y, (floori(x / 3.0) + floori(y / 5.0)) % 16)
		layer.mark_changed(Rect2i(0, 0, 64, 40))
		assert_str(session.convert_to_target(C64Profile.ID, mode_id, &"sprites_32", TargetConvert.Fit.STRETCH,
			true, ColorMapper.Dithering.ORDERED)).is_empty()
		assert_array(TargetCheck.clashes(session.document, _mode(mode_id))).override_failure_message(mode_id).is_empty()


# SpritePad ----------------------------------------------------------------------------------

func test_the_format_is_spritepad_s() -> void:
	var format: SpritePadFormat = _format()
	assert_str(format.filter()).is_equal("*.spd ; SpritePad")
	var old: PackedByteArray = PackedByteArray()
	old.resize(3 + 64 * 2)
	assert_bool(format.recognizes(old, "spd")).is_true()
	assert_bool(format.recognizes(old, "spr")).is_true()
	assert_bool(format.recognizes(old.slice(0, 100), "spd")).is_false()
	assert_bool(format.recognizes("SPD".to_ascii_buffer(), "spd")).is_true()
	assert_bool(format.recognizes(old, "koa")).is_false()


func test_a_file_is_read_into_sprites() -> void:
	# 1.8: background blue, multicolours white and yellow; two multicolour sprites.
	var bytes: PackedByteArray = PackedByteArray([BLUE, WHITE, YELLOW])
	for sprite: int in 2:
		var block: PackedByteArray = PackedByteArray()
		block.resize(64)
		block[0] = 0b00_01_10_11
		block[63] = (RED if sprite == 0 else CYAN) | 0x80
		bytes.append_array(block)
	var read: TargetImport = _format().read(bytes)
	assert_bool(read.is_ok()).is_true()
	assert_str(read.mode_id).is_equal(C64Profile.SPRITE_MULTICOLOR)
	assert_str(read.screen_id).is_equal("sprites_8")
	assert_int(read.background).is_equal(BLUE)
	assert_object(read.pixels.get_size()).is_equal(Vector2i(96, 21))
	# 00 is clear, 01 multicolour 1, 10 the sprite's colour, 11 multicolour 2.
	assert_int(IndexImage.get_coverage(read.pixels, 0, 0)).is_equal(0)
	assert_int(IndexImage.get_index(read.pixels, 1, 0)).is_equal(WHITE)
	assert_int(IndexImage.get_index(read.pixels, 2, 0)).is_equal(RED)
	assert_int(IndexImage.get_index(read.pixels, 3, 0)).is_equal(YELLOW)
	assert_int(IndexImage.get_index(read.pixels, 14, 0)).is_equal(CYAN)
	assert_array(Array(read.cells.colors_at(Vector2i(12, 0)))).contains_exactly([CYAN, WHITE, YELLOW])
	# The same in an "SPD" version 1 file (count stored less one, no animations).
	var versioned: PackedByteArray = "SPD".to_ascii_buffer()
	versioned.append_array(PackedByteArray([1, 1, 0, BLUE, WHITE, YELLOW]))
	versioned.append_array(bytes.slice(3))
	var again: TargetImport = _format().read(versioned)
	assert_bool(again.is_ok()).is_true()
	assert_object(again.pixels.get_data()).is_equal(read.pixels.get_data())
	# Version 5: a 20-byte header, the count a word at 5, colours at 13.
	var v5: PackedByteArray = "SPD".to_ascii_buffer()
	v5.append_array(PackedByteArray([5, 0, 2, 0, 0, 0, 0, 0, 1, 1, BLUE, WHITE, YELLOW, 0, 0, 0, 0]))
	v5.append_array(bytes.slice(3))
	assert_object(_format().read(v5).pixels.get_data()).is_equal(read.pixels.get_data())
	# Hires: 1 is the sprite's colour.
	var hires: PackedByteArray = PackedByteArray([BLACK, 0, 0])
	var block: PackedByteArray = PackedByteArray()
	block.resize(64)
	block[0] = 0b1010_0000
	block[63] = GREEN
	hires.append_array(block)
	var one: TargetImport = _format().read(hires)
	assert_str(one.mode_id).is_equal(C64Profile.SPRITE_HIRES)
	assert_str(one.screen_id).is_equal("sprites_1")
	assert_int(IndexImage.get_index(one.pixels, 0, 0)).is_equal(GREEN)
	assert_int(IndexImage.get_coverage(one.pixels, 1, 0)).is_equal(0)
	assert_int(IndexImage.get_index(one.pixels, 2, 0)).is_equal(GREEN)
	var unknown: PackedByteArray = "SPD".to_ascii_buffer()
	unknown.append_array(PackedByteArray([9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
	assert_str(_format().read(unknown).error).contains("version 9")


func test_a_file_comes_back_byte_for_byte() -> void:
	var seeds: PackedInt32Array = PackedInt32Array([3, 4, 5, 6, 7])
	var counts: PackedInt32Array = PackedInt32Array([1, 8, 21, 5, 64])
	for case: int in seeds.size():
		var seed_value: int = seeds[case]
		var bytes: PackedByteArray = _random_file(seed_value, counts[case], case < 3)
		var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(session.import_picture(_save(bytes, "random.spd"))).is_empty()
		assert_bool(session.document.dirty).is_false()
		assert_array(TargetCheck.clashes(session.document, _mode(session.document.target_mode))).is_empty()
		assert_str(session.export_target(_path("again.spd"))).is_empty()
		var again: PackedByteArray = FileAccess.get_file_as_bytes(_path("again.spd"))
		assert_int(again.size()).override_failure_message("seed %d" % seed_value).is_equal(bytes.size())
		var first_difference: int = -1
		for at: int in bytes.size():
			if first_difference < 0 and bytes[at] != again[at]:
				first_difference = at
		assert_int(first_difference).override_failure_message("seed %d" % seed_value).is_equal(-1)


func test_a_drawn_sheet_is_written_and_read_back() -> void:
	var session: EditorSession = _session(C64Profile.SPRITE_MULTICOLOR, 8)
	session.document.background_index = BLUE
	var layer: Layer = session.get_active_layer()
	for sprite: int in 3:
		var colours: PackedInt32Array = PackedInt32Array([BLUE, WHITE, PackedInt32Array([RED, CYAN, PURPLE])[sprite], YELLOW])
		for y: int in 21:
			for x: int in 12:
				layer.set_pixel(sprite * 12 + x, y, colours[(x + y * 3 + sprite) % 4])
	layer.mark_changed(Rect2i(0, 0, 96, 21))
	assert_str(session.export_target(_path("drawn.spd"))).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_path("drawn.spd"))
	# Three sprites: the empty ones after them are left out.
	assert_int(bytes.size()).is_equal(3 + 3 * 64)
	assert_int(bytes[0]).is_equal(BLUE)
	assert_int(bytes[3 + 63]).is_equal(0x80 | RED)
	var read: TargetImport = _format().read(bytes)
	var drawn: Image = layer.get_image()
	for y: int in 21:
		for x: int in 96:
			var expected: int = IndexImage.get_index(drawn, x, y) if IndexImage.get_coverage(drawn, x, y) > 0 else BLUE
			var got: int = IndexImage.get_index(read.pixels, x, y) if IndexImage.get_coverage(read.pixels, x, y) > 0 else BLUE
			assert_int(got).override_failure_message("pixel %d, %d" % [x, y]).is_equal(expected)
	# Raw blocks: the same sprites without the colours.
	assert_str(session.export_target(_path("drawn.bin"))).is_empty()
	assert_object(FileAccess.get_file_as_bytes(_path("drawn.bin"))).is_equal(bytes.slice(3))


func test_a_sheet_breaking_the_limits_is_not_written() -> void:
	var session: EditorSession = _session(C64Profile.SPRITE_HIRES, 8)
	var layer: Layer = session.get_active_layer()
	_paint(layer, Rect2i(0, 0, 1, 1), RED)
	_paint(layer, Rect2i(1, 0, 1, 1), CYAN)
	assert_str(session.export_target(_path("broken.spd"))).contains("1 sprite breaks the C64's limits")
	assert_bool(FileAccess.file_exists(_path("broken.spd"))).is_false()


func test_the_menus_offer_sprites() -> void:
	assert_str(PictureImport.import_filters()[0]).contains("*.spd")
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	assert_str(screen.session.new_target_document(C64Profile.ID, C64Profile.SPRITE_HIRES, &"sprites_8")).is_empty()
	assert_array(Array(screen.target_filters())).contains_exactly(["*.spd ; SpritePad", "*.bin ; Sprite blocks (raw)"])
	(screen.find_child("Image", true, false) as PopupMenu).about_to_popup.emit()
	var target: PopupMenu = screen.find_child("Target", true, false) as PopupMenu
	var texts: Array[String] = []
	for at: int in target.item_count:
		texts.append(target.get_item_text(at))
	assert_array(texts).contains(["C64, Hires Sprites (8 sprites) — 192×21",
		"C64, Multicolour Sprites (64 sprites) — 96×168"])
