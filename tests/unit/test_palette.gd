extends GdUnitTestSuite


func test_size_is_kept_between_2_and_256() -> void:
	assert_int(Palette.new(PackedColorArray([Color.RED])).size()).is_equal(2)
	var many: PackedColorArray = PackedColorArray()
	many.resize(300)
	assert_int(Palette.new(many).size()).is_equal(256)
	var palette: Palette = Palette.grayscale(16)
	assert_bool(palette.resize(1)).is_false()
	assert_bool(palette.resize(257)).is_false()
	assert_bool(palette.resize(256)).is_true()
	assert_int(palette.size()).is_equal(256)
	assert_that(palette.get_color(255)).is_equal(Color.BLACK)


func test_grayscale_runs_black_to_white() -> void:
	var palette: Palette = Palette.grayscale(4)
	assert_that(palette.get_color(0)).is_equal(Color8(0, 0, 0))
	assert_that(palette.get_color(1)).is_equal(Color8(85, 85, 85))
	assert_that(palette.get_color(3)).is_equal(Color8(255, 255, 255))


func test_colours_are_opaque() -> void:
	var palette: Palette = Palette.new(PackedColorArray([Color(1, 0, 0, 0.2), Color.BLUE]))
	assert_float(palette.get_color(0).a).is_equal(1.0)


func test_snap_to_bit_depths() -> void:
	var color: Color = Color8(130, 7, 250)
	assert_that(Palette.snap(color, 8)).is_equal(color)
	# 4 bits: 130 -> 8 -> 0x88, 7 -> 0 -> 0x00, 250 -> 15 -> 0xFF.
	assert_that(Palette.snap(color, 4)).is_equal(Color8(0x88, 0x00, 0xFF))
	# 6 bits: 130 -> 32 -> 130, 7 -> 2 -> 8, 250 -> 62 -> 251.
	assert_that(Palette.snap(color, 6)).is_equal(Color8(130, 8, 251))
	# 3 bits: 130 -> 4 -> 146.
	assert_int(Palette.snap(color, 3).r8).is_equal(146)
	# 2 bits (Amiga ECS Super-HiRes): 130 -> 2 -> 170, 7 -> 0, 250 -> 3 -> 255.
	assert_that(Palette.snap(color, 2)).is_equal(Color8(170, 0, 255))


func test_edits_snap_to_the_palette_bit_depth() -> void:
	var palette: Palette = Palette.grayscale(4)
	palette.bit_depth = 4
	assert_bool(palette.set_color(1, Color8(130, 7, 250))).is_true()
	assert_that(palette.get_color(1)).is_equal(Color8(0x88, 0x00, 0xFF))


func test_unsupported_bit_depths_are_refused() -> void:
	var palette: Palette = Palette.grayscale(4)
	assert_error(func() -> void: palette.bit_depth = 5) \
		.is_push_error("Unsupported palette bit depth 5")
	assert_int(palette.bit_depth).is_equal(8)


func test_locked_palettes_refuse_edits() -> void:
	var palette: Palette = Palette.grayscale(4)
	palette.locked = true
	assert_bool(palette.set_color(0, Color.RED)).is_false()
	assert_bool(palette.resize(8)).is_false()
	assert_bool(palette.set_colors(PackedColorArray([Color.RED, Color.BLUE]))).is_false()
	assert_that(palette.get_color(0)).is_equal(Color.BLACK)
	assert_int(palette.size()).is_equal(4)


func test_out_of_range_edits_are_refused() -> void:
	var palette: Palette = Palette.grayscale(4)
	assert_bool(palette.set_color(4, Color.RED)).is_false()
	assert_bool(palette.set_color(-1, Color.RED)).is_false()


func test_edits_emit_changed_once() -> void:
	var palette: Palette = Palette.grayscale(4)
	var count: Array[int] = [0]
	palette.changed.connect(func() -> void: count[0] += 1)
	palette.set_color(2, Color.RED)
	palette.set_color(2, Color.RED)
	assert_int(count[0]).is_equal(1)


func test_get_colors_is_a_copy() -> void:
	var palette: Palette = Palette.grayscale(4)
	var colors: PackedColorArray = palette.get_colors()
	colors[0] = Color.RED
	assert_that(palette.get_color(0)).is_equal(Color.BLACK)


func test_clone_is_equal_and_independent() -> void:
	var palette: Palette = Palette.grayscale(8, "Greys")
	palette.bit_depth = 6
	palette.locked = true
	var copy: Palette = palette.clone()
	assert_bool(copy.equals(palette)).is_true()
	copy.locked = false
	copy.set_color(0, Color.RED)
	assert_bool(copy.equals(palette)).is_false()
	assert_that(palette.get_color(0)).is_equal(Color.BLACK)
