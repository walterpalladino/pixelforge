extends GdUnitTestSuite
## OKLab conversion and palette reordering, remapping and gradients.


func _close(a: Color, b: Color, tolerance: float = 1.0 / 255.0) -> bool:
	return absf(a.r - b.r) <= tolerance and absf(a.g - b.g) <= tolerance and absf(a.b - b.b) <= tolerance


# OKLab --------------------------------------------------------------------------

func test_oklab_reference_values() -> void:
	var white: Vector3 = Oklab.from_color(Color.WHITE)
	assert_float(white.x).is_equal_approx(1.0, 0.0001)
	assert_float(white.y).is_equal_approx(0.0, 0.0001)
	assert_float(white.z).is_equal_approx(0.0, 0.0001)
	assert_that(Oklab.from_color(Color.BLACK)).is_equal(Vector3.ZERO)
	# Published values for sRGB red, green and blue.
	var red: Vector3 = Oklab.from_color(Color(1, 0, 0))
	assert_float(red.x).is_equal_approx(0.627955, 0.0001)
	assert_float(red.y).is_equal_approx(0.224863, 0.0001)
	assert_float(red.z).is_equal_approx(0.125846, 0.0001)
	var green: Vector3 = Oklab.from_color(Color(0, 1, 0))
	assert_float(green.x).is_equal_approx(0.866440, 0.0001)
	assert_float(green.y).is_equal_approx(-0.233888, 0.0001)
	var blue: Vector3 = Oklab.from_color(Color(0, 0, 1))
	assert_float(blue.x).is_equal_approx(0.452014, 0.0001)
	assert_float(blue.z).is_equal_approx(-0.311528, 0.0001)


func test_oklab_round_trips() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 7
	for count: int in 200:
		var color: Color = Color8(random.randi_range(0, 255), random.randi_range(0, 255), random.randi_range(0, 255))
		var back: Color = Oklab.to_color(Oklab.from_color(color))
		if not _close(color, back, 0.5 / 255.0):
			fail("%s came back as %s" % [color, back])
			return


func test_nearest_colour_looks_closest() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE, Color(0.5, 0, 0), Color.BLUE])
	assert_int(Oklab.nearest(Color(0.9, 0.9, 0.95), colors)).is_equal(1)
	assert_int(Oklab.nearest(Color(0.6, 0.1, 0.1), colors)).is_equal(2)
	assert_int(Oklab.nearest(Color(0.1, 0.1, 0.1), colors)).is_equal(0)
	# Only the first entries count when asked.
	assert_int(Oklab.nearest(Color.BLUE, colors, 3)).is_not_equal(3)


# Orders and tables --------------------------------------------------------------

func test_moves_and_swaps() -> void:
	assert_array(Array(PaletteOps.moved(5, 1, 3))).is_equal([0, 2, 3, 1, 4])
	assert_array(Array(PaletteOps.moved(5, 3, 0))).is_equal([3, 0, 1, 2, 4])
	assert_array(Array(PaletteOps.moved(5, 3, 9))).is_equal([0, 1, 2, 3, 4])
	assert_array(Array(PaletteOps.swapped(4, 0, 3))).is_equal([3, 1, 2, 0])
	var colors: PackedColorArray = PackedColorArray([Color.RED, Color.GREEN, Color.BLUE])
	assert_array(Array(PaletteOps.reordered(colors, PaletteOps.moved(3, 0, 2)))) \
		.is_equal([Color.GREEN, Color.BLUE, Color.RED])


func test_follow_table_sends_pixels_after_their_colour() -> void:
	var table: PackedByteArray = PaletteOps.follow_table(PaletteOps.moved(5, 1, 3))
	assert_int(table[1]).is_equal(3)
	assert_int(table[2]).is_equal(1)
	assert_int(table[3]).is_equal(2)
	assert_int(table[0]).is_equal(0)
	assert_int(table[200]).is_equal(200)
	assert_bool(PaletteOps.is_identity(table)).is_false()
	assert_bool(PaletteOps.is_identity(PaletteOps.identity_table())).is_true()


func test_remapping_leaves_transparent_pixels_alone() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([0, 1, IndexImage.EMPTY, 2]), Vector2i(4, 1))
	var table: PackedByteArray = PaletteOps.identity_table()
	table[0] = 5
	table[2] = 9
	var remapped: Image = PaletteOps.remapped(picture, table)
	assert_array(Array(IndexImage.to_indices(remapped))).is_equal([5, 1, IndexImage.EMPTY, 9])
	assert_int(remapped.get_pixel(2, 0).r8).is_equal(0)
	assert_array(Array(IndexImage.to_indices(picture))).is_equal([0, 1, IndexImage.EMPTY, 2])


func test_used_indices_and_duplicates() -> void:
	var a: Image = IndexImage.from_indices(PackedInt32Array([3, IndexImage.EMPTY]), Vector2i(2, 1))
	var b: Image = IndexImage.from_indices(PackedInt32Array([7, 3]), Vector2i(2, 1))
	var used: PackedByteArray = PaletteOps.used_indices([a, b])
	assert_int(used[3]).is_equal(1)
	assert_int(used[7]).is_equal(1)
	assert_int(used[0]).is_equal(0)
	var table: PackedByteArray = PaletteOps.duplicates_table(
		PackedColorArray([Color.RED, Color.BLUE, Color.RED, Color.BLUE, Color.GREEN]))
	assert_array(Array(table.slice(0, 5))).is_equal([0, 1, 0, 1, 4])


func test_shrinking_sends_removed_entries_to_the_closest_kept_colour() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE, Color(0.95, 0.95, 0.9),
		Color(0.1, 0.05, 0.1)])
	var table: PackedByteArray = PaletteOps.shrink_table(colors, 2)
	assert_array(Array(table.slice(0, 4))).is_equal([0, 1, 1, 0])


# Gradients and sorting ----------------------------------------------------------

func test_gradients_in_rgb_and_oklab() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.RED, Color.RED, Color.RED, Color.WHITE])
	var plain: PackedColorArray = PaletteOps.gradient(colors, 4, 0, false)
	assert_that(plain[0]).is_equal(Color.BLACK)
	assert_that(plain[4]).is_equal(Color.WHITE)
	assert_bool(_close(plain[2], Color(0.5, 0.5, 0.5))).is_true()
	var even: PackedColorArray = PaletteOps.gradient(colors, 0, 4, true)
	# OKLab steps evenly in lightness, so the middle grey is darker than 50%.
	assert_float(Oklab.from_color(even[2]).x).is_equal_approx(0.5, 0.001)
	assert_float(even[2].r).is_less(0.45)
	assert_array(Array(PaletteOps.gradient(colors, 1, 2, true))).is_equal(Array(colors))


func test_sorting_ranges() -> void:
	var colors: PackedColorArray = PackedColorArray([Color.MAGENTA, Color.WHITE, Color(0.2, 0.2, 0.2),
		Color.BLUE, Color.RED, Color.YELLOW])
	assert_array(Array(PaletteOps.sorted(colors, 1, 5, PaletteOps.SortKey.LUMINANCE))).is_equal([0, 2, 3, 4, 5, 1])
	# Greys first, then by hue (red, yellow, blue).
	assert_array(Array(PaletteOps.sorted(colors, 1, 5, PaletteOps.SortKey.HUE))).is_equal([0, 2, 1, 4, 5, 3])
	var same: PackedColorArray = PackedColorArray([Color.RED, Color.RED, Color.RED])
	assert_array(Array(PaletteOps.sorted(same, 0, 2, PaletteOps.SortKey.HUE))).is_equal([0, 1, 2])
