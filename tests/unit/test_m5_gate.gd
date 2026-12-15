extends GdUnitTestSuite
## Gate M5 (M5-G): every picture format round-trips through the app without
## changing a pixel or a palette entry. Each document goes out through the main
## screen's export (MainScreen.export_indexed(), what File > Export Picture runs
## once a file is picked) and comes back through its import (import_from()), then
## the imported document must hold exactly the exported frame and palette.
##
## The matrix: every extension; palettes of 2 to 256 entries (so every bit depth
## each writer picks); canvas widths that are odd, not a multiple of 8 or of 16
## (row padding, bit planes, words); random colours, colours whose low nibbles are
## all 0 (which an ILBM reader could take for an old 4-bit palette) and repeated
## entries; two layers flattened; transparency where the format keeps it. Then
## ILBM cycle ranges, animated GIF frames, and writing the same file twice.

const EXTENSIONS: Array[String] = ["png", "gif", "iff", "ilbm", "lbm", "bmp", "pcx"]
## Formats that keep transparent pixels as they are.
const KEEP_TRANSPARENCY: Array[String] = ["png", "gif", "iff", "ilbm", "lbm"]
const COUNTS: Array[int] = [2, 3, 4, 5, 8, 15, 16, 17, 32, 64, 100, 128, 200, 255, 256]
const SIZES: Array[Vector2i] = [Vector2i(17, 16), Vector2i(33, 9), Vector2i(23, 13), Vector2i(9, 8)]
enum Colors { RANDOM, NIBBLES, REPEATS }

var _folder: String = ""
var _screen: MainScreen = null
var _trips: int = 0


func before() -> void:
	_screen = MainScreen.new()
	add_child(_screen)


func after() -> void:
	_screen.free()


func before_test() -> void:
	_folder = create_temp_dir("m5_gate")


func after_test() -> void:
	# Replaced documents' layer views go with queue_free(): let that happen.
	await get_tree().process_frame


static func palette_of(count: int, kind: Colors, seed_value: int) -> Palette:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		match kind:
			Colors.RANDOM:
				colors.append(Color8(random.randi_range(0, 255), random.randi_range(0, 255), random.randi_range(0, 255)))
			Colors.NIBBLES:
				colors.append(Color8(random.randi_range(0, 15) * 16, random.randi_range(0, 15) * 16,
					random.randi_range(0, 15) * 16))
			Colors.REPEATS:
				var grey: int = (index / 3 * 37) % 256
				colors.append(Color8(grey, grey, grey))
	colors[0] = Color.BLACK
	# The brightest entry; for NIBBLES it keeps every low nibble 0 too.
	if count > 1:
		colors[count - 1] = Color8(240, 240, 240) if kind == Colors.NIBBLES else Color.WHITE
	return Palette.new(colors, "Gate")


## Every index at least once (when the canvas has room), then a mix; a small
## second layer on top; holes when `holes`.
static func document_of(size: Vector2i, palette: Palette, holes: bool, seed_value: int) -> Document:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var document: Document = Document.create(size, palette)
	var bottom: Layer = document.get_layer(0)
	var count: int = palette.size()
	for y: int in size.y:
		for x: int in size.x:
			var at: int = y * size.x + x
			bottom.set_pixel(x, y, at if at < count else random.randi_range(0, count - 1))
	if holes:
		for at: int in 5:
			var spot: Vector2i = Vector2i(random.randi_range(0, size.x - 1), random.randi_range(0, size.y - 1))
			IndexImage.put(bottom.get_image(), spot.x, spot.y, 0, 0)
	var top: Layer = document.new_layer("Top")
	top.set_pixel(1, 1, count - 1)
	top.set_pixel(2, 1, count / 2)
	document.add_layer(top)
	return document


## Out through the app and back in. Returns the document read back.
func _round_trip(document: Document, file: String) -> Document:
	_screen.session.set_document(document)
	var path: String = _folder.path_join(file)
	assert_str(_screen.export_indexed(path, false, true)).override_failure_message(file + ": export").is_empty()
	assert_array(Array(_screen.session.export_warnings)).override_failure_message(file + ": export warnings").is_empty()
	assert_str(_screen.import_from(path)).override_failure_message(file + ": import").is_empty()
	assert_array(Array(_screen.session.open_warnings)).override_failure_message(file + ": import warnings").is_empty()
	_trips += 1
	return _screen.session.document


func _assert_same(sent: Document, back: Document, label: String) -> void:
	assert_that(back.size).override_failure_message(label + ": size").is_equal(sent.size)
	assert_that(back.get_palette().get_colors()).override_failure_message(label + ": palette") \
		.is_equal(sent.get_palette().get_colors())
	assert_int(back.layer_count()).override_failure_message(label + ": layers").is_equal(1)
	assert_bool(IndexImage.same(back.get_layer(0).get_image(), FrameCompositor.indexed_at(sent, 0.0))) \
		.override_failure_message(label + ": pixels").is_true()


func test_every_format_every_depth_and_size() -> void:
	var seed_value: int = 1
	for extension: String in EXTENSIONS:
		for count: int in COUNTS:
			for size: Vector2i in SIZES:
				for kind: Colors in [Colors.RANDOM, Colors.NIBBLES, Colors.REPEATS]:
					seed_value += 1
					var sent: Document = document_of(size, palette_of(count, kind, seed_value), false, seed_value)
					var label: String = "%s, %d colours, %dx%d, %s" % [extension, count, size.x, size.y, Colors.keys()[kind]]
					_assert_same(sent, _round_trip(sent, "trip." + extension), label)
	assert_int(_trips).is_equal(EXTENSIONS.size() * COUNTS.size() * SIZES.size() * 3)


func test_transparency_where_the_format_keeps_it() -> void:
	var seed_value: int = 1000
	for extension: String in KEEP_TRANSPARENCY:
		for count: int in COUNTS:
			# PNG and GIF need a spare entry for transparency (256 is filled, see M5-16).
			if count == 256 and extension in ["png", "gif"]:
				continue
			seed_value += 1
			var sent: Document = document_of(Vector2i(33, 9), palette_of(count, Colors.RANDOM, seed_value), true,
				seed_value)
			var back: Document = _round_trip(sent, "holes." + extension)
			_assert_same(sent, back, "%s, %d colours, holes" % [extension, count])
			assert_bool(IndexImage.same(back.get_layer(0).get_image(), FrameCompositor.indexed_at(sent, 0.0))).is_true()


func test_exporting_what_was_imported_writes_the_same_file() -> void:
	for extension: String in EXTENSIONS:
		var sent: Document = document_of(Vector2i(23, 13), palette_of(40, Colors.RANDOM, 7), false, 7)
		_round_trip(sent, "first." + extension)
		var first: PackedByteArray = FileAccess.get_file_as_bytes(_folder.path_join("first." + extension))
		_round_trip(_screen.session.document, "second." + extension)
		var second: PackedByteArray = FileAccess.get_file_as_bytes(_folder.path_join("second." + extension))
		assert_that(second).override_failure_message(extension).is_equal(first)


func test_ilbm_cycle_ranges_come_back() -> void:
	var sent: Document = document_of(Vector2i(17, 16), palette_of(32, Colors.RANDOM, 9), false, 9)
	sent.get_layer(1).use_document_ranges = true
	sent.get_layer(0).use_document_ranges = true
	sent.cycle_ranges.add(CycleRange.create(1, 8, 7.5))
	sent.cycle_ranges.add(CycleRange.create(10, 20, 0.1, CycleRange.Direction.REVERSE))
	var still: CycleRange = CycleRange.create(22, 30, 60.0)
	still.active = false
	sent.cycle_ranges.add(still)
	for extension: String in ["iff", "ilbm", "lbm"]:
		var back: Document = _round_trip(sent, "ranges." + extension)
		_assert_same(sent, back, extension + " with ranges")
		var ranges: Array[CycleRange] = back.cycle_ranges.get_ranges()
		assert_int(ranges.size()).is_equal(3)
		for at: int in 3:
			var want: CycleRange = sent.cycle_ranges.get_ranges()[at]
			assert_int(ranges[at].start_index).is_equal(want.start_index)
			assert_int(ranges[at].end_index).is_equal(want.end_index)
			assert_int(ranges[at].direction).is_equal(want.direction)
			assert_bool(ranges[at].active).is_equal(want.active)
			assert_float(ranges[at].speed).is_equal_approx(want.speed, 0.000001)
		assert_bool(back.get_layer(0).use_document_ranges).is_true()


func test_animated_gif_frames_come_back_as_layers() -> void:
	var sent: Document = document_of(Vector2i(17, 16), palette_of(24, Colors.RANDOM, 11), true, 11)
	sent.get_layer(0).cycle_ranges.add(CycleRange.create(2, 9, 10.0))
	sent.get_layer(1).cycle_ranges.add(CycleRange.create(12, 23, 5.0, CycleRange.Direction.PING_PONG))
	_screen.session.set_document(sent)
	var path: String = _folder.path_join("moving.gif")
	assert_str(_screen.export_indexed(path, true, true)).is_empty()
	# The frames the export keeps: one per change over the loop.
	var expected: Array[Image] = []
	for step: int in PictureExport.loop_of(sent).frames:
		var frame: Image = FrameCompositor.indexed_at(sent, float(step) / CycleMath.FRAME_RATE)
		if expected.is_empty() or not IndexImage.same(expected[expected.size() - 1], frame):
			expected.append(frame)
	assert_str(_screen.session.import_picture(path, true)).is_empty()
	var back: Document = _screen.session.document
	assert_int(back.layer_count()).is_equal(mini(expected.size(), Document.MAX_LAYERS))
	assert_that(back.get_palette().get_colors()).is_equal(sent.get_palette().get_colors())
	for at: int in back.layer_count():
		assert_bool(IndexImage.same(back.get_layer(at).get_image(), expected[at])) \
			.override_failure_message("frame %d" % at).is_true()
