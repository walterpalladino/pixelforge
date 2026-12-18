extends GdUnitTestSuite
## M7-20: Amiga hold-and-modify (HAM6). Pixels stay palette entries (up to 256
## colours at 4 bits per channel); entries 0-15 are the base colours, and a pixel
## clashes when its colour is no base colour and differs from its left
## neighbour's in two or three channels. HAM ILBM files are written as HAM codes
## and read back as colours.

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("amiga_ham")
	_folder = create_temp_dir("amiga_ham_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _mode(mode_id: StringName = AmigaProfile.HAM) -> TargetMode:
	return TargetProfiles.find(AmigaProfile.ID).get_mode(mode_id)


## 16 base colours (0 black, 1 white, 2 red, 3 green, 4 blue, the rest greys),
## then the given 12-bit keys.
func _colors(extra: Array[int]) -> PackedColorArray:
	var keys: Array[int] = [0x000, 0xFFF, 0xF00, 0x0F0, 0x00F]
	for grey: int in range(5, 16):
		keys.append(grey * 0x111)
	keys.append_array(extra)
	var colors: PackedColorArray = PackedColorArray()
	for key: int in keys:
		colors.append(HamRule.color_of(key))
	return colors


## A picture of the given rows of entries.
func _picture(rows: Array[PackedInt32Array]) -> Image:
	var picture: Image = IndexImage.create(Vector2i(rows[0].size(), rows.size()))
	for y: int in rows.size():
		for x: int in rows[y].size():
			IndexImage.put(picture, x, y, rows[y][x], IndexImage.OPAQUE)
	return picture


func _rects(clashes: Array[TargetClash]) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	for clash: TargetClash in clashes:
		found.append(clash.rect)
	return found


## Pixels that break HAM in `row` of `picture`.
func _broken(rule: HamRule, picture: Image, colors: PackedColorArray, row: int) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	for clash: TargetClash in rule.check(picture, 0, Rect2i(0, row, picture.get_width(), 1), colors):
		for x: int in range(clash.rect.position.x, clash.rect.end.x):
			found[x] = true
	return found


## A colourful 256-entry document, pixels in diagonal bands.
func _colourful_session(size: Vector2i) -> EditorSession:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in 256:
		colors.append(Color.from_hsv(index / 256.0, 0.5 + (index % 4) * 0.15, 0.4 + (index % 3) * 0.25))
	var session: EditorSession = EditorSession.new(Document.create(size, Palette.new(colors)))
	var layer: Layer = session.get_active_layer()
	for y: int in size.y:
		for x: int in size.x:
			layer.set_pixel(x, y, (x / 3 + y / 5) % 256)
	layer.mark_changed(Rect2i(Vector2i.ZERO, size))
	return session


# The modes ------------------------------------------------------------------------------

func test_ham_modes_hold_256_colours_with_the_rule_and_the_codes_view() -> void:
	for mode_id: StringName in [AmigaProfile.HAM, AmigaProfile.HAM_LACED]:
		var mode: TargetMode = _mode(mode_id)
		assert_bool(mode is HamMode).is_true()
		assert_int(mode.colors).is_equal(256)
		assert_int(mode.bit_depth).is_equal(4)
		assert_bool(mode.rules[0] is HamRule).is_true()
		assert_bool(mode.rules[0].uses_colors).is_true()
		assert_bool(mode.attribute_views.any(func(view: AttributeView) -> bool: return view is HamCodesView)) \
			.is_true()
	assert_object(_mode().screens[0].size).is_equal(Vector2i(320, 256))
	assert_object(_mode(AmigaProfile.HAM_LACED).screens[1].size).is_equal(Vector2i(320, 400))
	assert_int(AmigaIlbmFormat.planes_of(_mode())).is_equal(6)
	assert_int(AmigaProfile.camg_of(AmigaProfile.HAM_LACED, &"ntsc")).is_equal(0x11804)


func test_channels_and_keys() -> void:
	assert_int(HamRule.key_of(Color8(0xFF, 0x88, 0x11))).is_equal(0xF81)
	assert_object(HamRule.color_of(0xF81)).is_equal(Color8(0xFF, 0x88, 0x11))
	assert_int(HamRule.changed_channels(0x123, 0x123)).is_equal(0)
	assert_int(HamRule.changed_channels(0x123, 0x923)).is_equal(1)
	assert_int(HamRule.changed_channels(0x123, 0x1A9)).is_equal(2)
	assert_int(HamRule.changed_channels(0x123, 0x000)).is_equal(3)


# The rule -------------------------------------------------------------------------------

func test_pixels_breaking_ham_clash_in_runs() -> void:
	# 16: red 5 (from black), 17: then green 5, 18: then green and blue changed.
	var colors: PackedColorArray = _colors([0x500, 0x550, 0x5A5])
	var rule: HamRule = HamRule.new()
	var picture: Image = _picture([
		PackedInt32Array([16, 17, 18, 1, 18, 18, 2]),
		PackedInt32Array([17, 16, 0, 0, 0, 0, 0]),
	])
	var clashes: Array[TargetClash] = rule.check(picture, 0, Rect2i(0, 0, 7, 2), colors)
	# Row 0: 18 after 17, 18 after white (then 18 after 18 is fine); row 1: 17 from black.
	assert_array(_rects(clashes)).contains_exactly([Rect2i(2, 0, 1, 1), Rect2i(4, 0, 1, 1), Rect2i(0, 1, 1, 1)])
	assert_str(clashes[0].message).is_equal(HamRule.MESSAGE)
	# A run of broken pixels is one clash.
	var run: Image = _picture([PackedInt32Array([18, 17, 18, 1])])
	assert_array(_rects(rule.check(run, 0, Rect2i(0, 0, 4, 1), colors))).contains_exactly([Rect2i(0, 0, 3, 1)])
	# Checking part of a row starts from the pixel to its left.
	assert_array(_rects(rule.check(picture, 0, Rect2i(4, 0, 3, 1), colors))).contains_exactly([Rect2i(4, 0, 1, 1)])
	assert_array(_rects(rule.check(picture, 0, Rect2i(5, 0, 2, 1), colors))).is_empty()


func test_base_colours_are_the_first_16_entries_only() -> void:
	# Entry 16 is white again, entry 17 a colour two channels from black: it breaks
	# HAM even though it is in the palette.
	var colors: PackedColorArray = _colors([0xFFF, 0x0AA])
	var rule: HamRule = HamRule.new()
	assert_array(rule.check(_picture([PackedInt32Array([16, 1, 0])]), 0, Rect2i(0, 0, 3, 1), colors)).is_empty()
	assert_int(rule.check(_picture([PackedInt32Array([17])]), 0, Rect2i(0, 0, 1, 1), colors).size()).is_equal(1)
	# A palette whose first entries hold the colour makes it a base.
	var based: PackedColorArray = _colors([])
	based[7] = HamRule.color_of(0x0AA)
	assert_array(rule.check(_picture([PackedInt32Array([7])]), 0, Rect2i(0, 0, 1, 1), based)).is_empty()


func test_changing_a_pixel_rechecks_its_right_neighbour() -> void:
	var rule: HamRule = HamRule.new()
	assert_object(rule.places(Rect2i(3, 2, 1, 1), Vector2i(10, 10))).is_equal(Rect2i(2, 2, 3, 1))
	assert_object(rule.places(Rect2i(0, 0, 10, 1), Vector2i(10, 10))).is_equal(Rect2i(0, 0, 10, 1))


func test_strict_mode_refuses_exactly_the_writes_that_break_a_pixel() -> void:
	var colors: PackedColorArray = _colors([0x500, 0x550, 0x5A5, 0x0A0, 0x5AF])
	var rule: HamRule = HamRule.new()
	var size: Vector2i = Vector2i(8, 3)
	var picture: Image = IndexImage.create(size)
	var shown: Callable = func(x: int, y: int) -> int: return IndexImage.get_index(picture, x, y)
	var judge: RuleJudge = rule.judge(shown, size, 0, colors)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 20
	var refused: int = 0
	for step: int in 1500:
		var pixel: Vector2i = Vector2i(random.randi_range(0, size.x - 1), random.randi_range(0, size.y - 1))
		var index: int = random.randi_range(0, colors.size() - 1)
		var broken_before: Dictionary[int, bool] = _broken(rule, picture, colors, pixel.y)
		var old: int = IndexImage.get_index(picture, pixel.x, pixel.y)
		# Asked before the write, as strict mode does.
		var answer: String = judge.refusal(pixel, index)
		assert_str(rule.refusal(shown, size, 0, pixel, index, colors)).is_equal(answer)
		IndexImage.put(picture, pixel.x, pixel.y, index, IndexImage.OPAQUE)
		var broken_after: Dictionary[int, bool] = _broken(rule, picture, colors, pixel.y)
		# Refused exactly when a pixel keeping HAM now breaks it.
		var breaks: bool = broken_after.keys().any(func(x: int) -> bool: return not broken_before.has(x))
		assert_str(answer).override_failure_message("step %d at %s: %s" % [step, pixel, answer]) \
			.is_equal(HamRule.MESSAGE if breaks else "")
		if breaks:
			refused += 1
			# Some refused writes go through anyway (an unguarded edit), so broken pixels come up too.
			if random.randi_range(0, 4) != 0:
				IndexImage.put(picture, pixel.x, pixel.y, old, IndexImage.OPAQUE)
		judge.forget()
	assert_int(refused).is_greater(50)


func test_fixing_mends_every_broken_pixel_and_keeps_good_ones() -> void:
	var colors: PackedColorArray = _colors([0x500, 0x550, 0x5A5, 0x0A0, 0x5AF])
	var rule: HamRule = HamRule.new()
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 4
	var rows: Array[PackedInt32Array] = []
	for y: int in 6:
		var row: PackedInt32Array = PackedInt32Array()
		for x: int in 12:
			row.append(random.randi_range(0, colors.size() - 1))
		rows.append(row)
	var picture: Image = _picture(rows)
	var whole: Rect2i = Rect2i(0, 0, 12, 6)
	assert_array(rule.check(picture, 0, whole, colors)).is_not_empty()
	var good: Image = picture.duplicate() as Image
	assert_int(rule.fix(picture, colors, 0, whole)).is_greater(0)
	assert_array(rule.check(picture, 0, whole, colors)).is_empty()
	# Pixels left of the first broken one in a row are as they were.
	for y: int in 6:
		var first: int = 12
		for clash: TargetClash in rule.check(good, 0, Rect2i(0, y, 12, 1), colors):
			first = mini(first, clash.rect.position.x)
		for x: int in first:
			assert_int(IndexImage.get_index(picture, x, y)).is_equal(IndexImage.get_index(good, x, y))
	# Nothing to fix: nothing changes.
	assert_int(rule.fix(picture, colors, 0, whole)).is_equal(0)


func test_fixing_part_of_a_row_mends_what_it_breaks_to_the_right() -> void:
	# 17 after 16 is fine; fixing pixel 0 (16 -> something else) can break 17.
	var colors: PackedColorArray = _colors([0x500, 0x550, 0x5A5])
	var rule: HamRule = HamRule.new()
	var picture: Image = _picture([PackedInt32Array([18, 17, 17, 17])])
	assert_int(rule.fix(picture, colors, 0, Rect2i(0, 0, 1, 1))).is_equal(1)
	assert_array(rule.check(picture, 0, Rect2i(0, 0, 4, 1), colors)).is_empty()


# Codes ----------------------------------------------------------------------------------

func test_rows_encode_to_ham_codes_and_decode_to_their_colours() -> void:
	var colors: PackedColorArray = _colors([0x500, 0x550, 0x5A5, 0x55A, 0xA5A])
	var lookup: HamRule.Lookup = HamRule.Lookup.new(colors)
	var row: PackedInt32Array = PackedInt32Array([16, 17, 17, 19, 1, 20, 18])
	var codes: PackedInt32Array = HamRule.encode_row(row, lookup)
	# red 5, green 5, the same (blue 0), blue 10, base 1, (from white: breaks), (breaks).
	assert_array(Array(codes)).contains_exactly([0x25, 0x35, 0x10, 0x1A, 1, -1, -1])
	var bases: PackedInt32Array = PackedInt32Array()
	for index: int in HamRule.BASES:
		bases.append(lookup.key_at(index))
	var shown: PackedInt32Array = HamRule.decode_row(codes.slice(0, 5), bases)
	assert_array(Array(shown)).contains_exactly([0x500, 0x550, 0x550, 0x55A, 0xFFF])
	# A base colour is written as its base entry even when reached by a change.
	assert_array(Array(HamRule.encode_row(PackedInt32Array([16, 2]), lookup))).contains_exactly([0x25, 2])
	# Every row the rule allows decodes to its own colours.
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 9
	for attempt: int in 50:
		var picture: Image = _picture([PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])])
		for x: int in 10:
			IndexImage.put(picture, x, 0, random.randi_range(0, colors.size() - 1), IndexImage.OPAQUE)
		var rule: HamRule = HamRule.new()
		rule.fix(picture, colors, 0, Rect2i(0, 0, 10, 1))
		var indices: PackedInt32Array = PackedInt32Array()
		var keys: Array[int] = []
		for x: int in 10:
			indices.append(IndexImage.get_index(picture, x, 0))
			keys.append(lookup.key_at(indices[x]))
		var encoded: PackedInt32Array = HamRule.encode_row(indices, lookup)
		assert_bool(encoded.has(-1)).is_false()
		assert_array(Array(HamRule.decode_row(encoded, bases))).is_equal(keys)


func test_the_codes_view_names_and_draws_each_code() -> void:
	var colors: PackedColorArray = _colors([0x500, 0x550, 0x5A5, 0x55A])
	var picture: Image = _picture([PackedInt32Array([0, 16, 17, 19, 18])])
	var shown: AttributePicture = AttributePicture.new(picture, 0, colors)
	var view: HamCodesView = HamCodesView.new()
	assert_str(String(view.id)).is_equal("ham_codes")
	assert_str(view.describe(shown, Vector2i(0, 0))).is_equal("Base 0")
	assert_str(view.describe(shown, Vector2i(1, 0))).is_equal("Red 5 (code 37)")
	assert_str(view.describe(shown, Vector2i(2, 0))).is_equal("Green 5 (code 53)")
	assert_str(view.describe(shown, Vector2i(3, 0))).is_equal("Blue 10 (code 26)")
	assert_str(view.describe(shown, Vector2i(4, 0))).is_equal("Breaks HAM")
	assert_array(Array(view.values(shown, Vector2i(1, 0)))).contains_exactly([37])
	assert_bool(view.can_edit(0)).is_false()
	var into: Image = Image.create_empty(5, 1, false, Image.FORMAT_RGBA8)
	view.render(shown, Rect2i(0, 0, 5, 1), into)
	assert_object(into.get_pixel(0, 0)).is_equal(HamCodesView.BASE)
	assert_object(into.get_pixel(1, 0)).is_equal(HamCodesView.RED)
	assert_object(into.get_pixel(2, 0)).is_equal(HamCodesView.GREEN)
	assert_object(into.get_pixel(3, 0)).is_equal(HamCodesView.BLUE)
	assert_object(into.get_pixel(4, 0)).is_equal(HamCodesView.BROKEN)


# The editor -----------------------------------------------------------------------------

func test_clashes_follow_palette_edits() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(AmigaProfile.ID, AmigaProfile.HAM, &"pal")).is_empty()
	assert_str(session.set_palette_color(0, Color.BLACK)).is_empty()
	assert_str(session.set_palette_color(20, HamRule.color_of(0x500))).is_empty()
	var layer: Layer = session.get_active_layer()
	layer.set_pixel(0, 0, 20)
	layer.mark_changed(Rect2i(0, 0, 1, 1))
	session.clashes.flush()
	assert_int(session.clashes.count()).is_equal(0)
	# Entry 20 now changes two channels from black: the pixel breaks HAM.
	assert_str(session.set_palette_color(20, HamRule.color_of(0x550))).is_empty()
	assert_int(session.clashes.count()).is_equal(1)
	assert_str(session.fix_clashes()).is_empty()
	assert_int(session.clashes.count()).is_equal(0)


func test_a_picture_converts_to_ham_within_256_colours() -> void:
	var session: EditorSession = _colourful_session(Vector2i(320, 200))
	var started: int = Time.get_ticks_msec()
	assert_str(session.convert_to_target(AmigaProfile.ID, AmigaProfile.HAM, &"ntsc", TargetConvert.Fit.STRETCH,
		true)).is_empty()
	var elapsed: int = Time.get_ticks_msec() - started
	assert_int(elapsed).override_failure_message("conversion took %d ms" % elapsed).is_less(8000)
	var document: Document = session.document
	assert_str(TargetCheck.target_text(document)).is_equal("amiga_ocs / ham / ntsc")
	var palette: Palette = document.get_palette()
	assert_int(palette.size()).is_between(17, 256)
	assert_int(palette.bit_depth).is_equal(4)
	for color: Color in palette.get_colors():
		assert_object(HamRule.color_of(HamRule.key_of(color))).is_equal(color)
	assert_array(TargetCheck.clashes(document, _mode())).is_empty()
	# More colours than base ones are used: HAM is doing its work.
	var used: Dictionary[int, bool] = {}
	var image: Image = document.get_layer(0).get_image()
	for y: int in range(0, 200, 4):
		for x: int in 320:
			used[IndexImage.get_index(image, x, y)] = true
	assert_int(used.keys().filter(func(index: int) -> bool: return index >= HamRule.BASES).size()).is_greater(20)


# ILBM -----------------------------------------------------------------------------------

func test_ham_files_hold_codes_with_16_registers() -> void:
	var session: EditorSession = _colourful_session(Vector2i(64, 32))
	assert_str(session.convert_to_target(AmigaProfile.ID, AmigaProfile.HAM, &"pal", TargetConvert.Fit.STRETCH,
		true)).is_empty()
	var path: String = _path("ham.iff")
	assert_str(session.export_target(path)).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var form: IffForm = IffForm.parse(bytes)
	assert_int(form.find("BMHD").data[8]).is_equal(6)
	assert_int(form.find("CMAP").data.size()).is_equal(16 * 3)
	assert_int(form.find("CAMG").reader().u32()).is_equal(0x21800)
	# Read back: the same colours at every pixel, and the HAM mode.
	var contents: PictureContents = IlbmCodec.read(bytes)
	assert_str(contents.error).is_empty()
	var picture: IndexedPicture = contents.frames[0]
	assert_int(picture.display_mode).is_equal(0x21800)
	var document: Document = session.document
	var image: Image = document.get_layer(0).get_image()
	for y: int in 32:
		for x: int in 64:
			assert_object(picture.colors[IndexImage.get_index(picture.pixels, x, y)]) \
				.is_equal(document.get_palette().get_color(IndexImage.get_index(image, x, y)))


func test_broken_pixels_refuse_the_export() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(AmigaProfile.ID, AmigaProfile.HAM, &"pal")).is_empty()
	assert_str(session.set_palette_color(0, Color.BLACK)).is_empty()
	assert_str(session.set_palette_color(20, HamRule.color_of(0x550))).is_empty()
	var layer: Layer = session.get_active_layer()
	layer.set_pixel(0, 0, 20)
	layer.set_pixel(0, 3, 20)
	layer.mark_changed(Rect2i(0, 0, 1, 4))
	assert_str(session.export_target(_path("broken.iff"))).contains("2 pixels break HAM")


## A HAM6 file of the given rows of codes, base colours `bases` (keys).
func _ham_file(rows: Array[PackedInt32Array], bases: PackedInt32Array) -> PackedByteArray:
	var colors: PackedColorArray = PackedColorArray()
	for key: int in bases:
		colors.append(HamRule.color_of(key))
	var picture: IndexedPicture = IndexedPicture.create(Vector2i(rows[0].size(), rows.size()), colors)
	for y: int in rows.size():
		for x: int in rows[y].size():
			IndexImage.put(picture.pixels, x, y, rows[y][x], IndexImage.OPAQUE)
	var options: IlbmCodec.WriteOptions = IlbmCodec.WriteOptions.new()
	options.planes = 6
	options.colors = 16
	options.four_bit = true
	options.display_mode = 0x21800
	options.mask = false
	return IlbmCodec.write(picture, options)


func test_reading_ham_gives_its_colours() -> void:
	var bases: PackedInt32Array = PackedInt32Array([0x000, 0xFFF, 0xF00, 0x0F0, 0x00F, 0x555, 0x666, 0x777,
		0x888, 0x999, 0xAAA, 0xBBB, 0xCCC, 0xDDD, 0xEEE, 0x111])
	# red 5, green 5, blue 10, base 1, blue 0.
	var contents: PictureContents = IlbmCodec.read(_ham_file([PackedInt32Array([0x25, 0x35, 0x1A, 1, 0x10])], bases))
	assert_str(contents.error).is_empty()
	assert_array(contents.warnings).is_empty()
	var picture: IndexedPicture = contents.frames[0]
	var keys: Array[int] = []
	for x: int in 5:
		keys.append(HamRule.key_of(picture.colors[IndexImage.get_index(picture.pixels, x, 0)]))
	assert_array(keys).contains_exactly([0x500, 0x550, 0x55A, 0xFFF, 0xFF0])
	# The base colours come first, as entries 0-15.
	for index: int in 16:
		assert_int(HamRule.key_of(picture.colors[index])).is_equal(bases[index])
	assert_int(picture.colors.size()).is_less_equal(256)


func test_ham_with_more_than_256_colours_is_read_as_full_colour() -> void:
	var bases: PackedInt32Array = PackedInt32Array()
	bases.resize(16)
	# Each row sets green, then walks red and blue: 16 x 16 x 2 colours.
	var rows: Array[PackedInt32Array] = []
	for y: int in 16:
		var row: PackedInt32Array = PackedInt32Array([0x30 | y])
		for step: int in 32:
			row.append(0x20 | (step / 2) if step % 2 == 0 else 0x10 | (step / 2))
		rows.append(row)
	var contents: PictureContents = IlbmCodec.read(_ham_file(rows, bases))
	assert_str(contents.error).is_empty()
	assert_object(contents.truecolor).is_not_null()
	assert_str(" ".join(contents.warnings)).contains("more than 256 colours")
	# Green y, red 15, blue 15 at the end of row y.
	assert_object(contents.truecolor.get_pixel(32, 7)).is_equal(HamRule.color_of(0xF7F))
