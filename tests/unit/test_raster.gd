extends GdUnitTestSuite
## Brushes, dithers, pixel-perfect, shapes, flood fill, range gradients, symmetry
## and wrapping.


## Pixels covered by runs, as a set.
func _covered(runs: Array[Rect2i]) -> Dictionary[Vector2i, int]:
	var cover: Dictionary[Vector2i, int] = {}
	for run: Rect2i in runs:
		for y: int in range(run.position.y, run.end.y):
			for x: int in range(run.position.x, run.end.x):
				cover[Vector2i(x, y)] = cover.get(Vector2i(x, y), 0) + 1
	return cover


## Rows of a small grid of runs, '#' covered and '.' not.
func _picture_of(runs: Array[Rect2i], area: Rect2i) -> Array[String]:
	var cover: Dictionary[Vector2i, int] = _covered(runs)
	var rows: Array[String] = []
	for y: int in range(area.position.y, area.end.y):
		var row: String = ""
		for x: int in range(area.position.x, area.end.x):
			row += "#" if cover.has(Vector2i(x, y)) else "."
		rows.append(row)
	return rows


func _points_picture(points: Array[Vector2i], area: Rect2i) -> Array[String]:
	var runs: Array[Rect2i] = []
	for point: Vector2i in points:
		runs.append(Rect2i(point, Vector2i.ONE))
	return _picture_of(runs, area)


# Brushes ------------------------------------------------------------------------

func test_brush_sizes_and_shapes() -> void:
	assert_array(Brush.offsets(Brush.Shape.SQUARE, 1)).is_equal([Vector2i.ZERO])
	assert_int(Brush.offsets(Brush.Shape.SQUARE, 5).size()).is_equal(25)
	assert_int(Brush.offsets(Brush.Shape.SQUARE, 32).size()).is_equal(1024)
	assert_int(Brush.offsets(Brush.Shape.SQUARE, 99).size()).is_equal(1024)
	assert_int(Brush.offsets(Brush.Shape.ROUND, 2).size()).is_equal(4)
	assert_array(_points_picture(Brush.offsets(Brush.Shape.ROUND, 3), Rect2i(-1, -1, 3, 3))) \
		.is_equal([".#.", "###", ".#."])
	assert_array(_points_picture(Brush.offsets(Brush.Shape.ROUND, 4), Rect2i(-2, -2, 4, 4))) \
		.is_equal([".##.", "####", "####", ".##."])
	assert_array(_points_picture(Brush.offsets(Brush.Shape.DIAMOND, 5), Rect2i(-2, -2, 5, 5))) \
		.is_equal(["..#..", ".###.", "#####", ".###.", "..#.."])


func test_brushes_are_symmetric_for_odd_sizes() -> void:
	for shape: Brush.Shape in [Brush.Shape.ROUND, Brush.Shape.DIAMOND]:
		for size: int in [3, 7, 15, 31]:
			var pixels: Array[Vector2i] = Brush.offsets(shape, size)
			for pixel: Vector2i in pixels:
				if not pixels.has(-pixel) or not pixels.has(Vector2i(pixel.y, pixel.x)):
					fail("shape %d size %d is not symmetric at %s" % [shape, size, pixel])


func test_stamps_are_copies() -> void:
	var stamp: Array[Vector2i] = Brush.stamp(Brush.Shape.SQUARE, 1, Vector2i(5, 6))
	assert_array(stamp).is_equal([Vector2i(5, 6)])
	assert_array(Brush.offsets(Brush.Shape.SQUARE, 1)).is_equal([Vector2i.ZERO])
	assert_that(Brush.bounds(4)).is_equal(Rect2i(-2, -2, 4, 4))


# Dithers ------------------------------------------------------------------------

func _primary_count(style: Dither.Style, density: float) -> int:
	var count: int = 0
	for y: int in 4:
		for x: int in 4:
			if Dither.is_primary(style, x, y, density):
				count += 1
	return count


func test_checker_and_bayer() -> void:
	assert_bool(Dither.is_primary(Dither.Style.CHECKER, 0, 0)).is_true()
	assert_bool(Dither.is_primary(Dither.Style.CHECKER, 1, 0)).is_false()
	assert_bool(Dither.is_primary(Dither.Style.CHECKER, 1, 1, 0.0)).is_true()
	for y: int in 4:
		for x: int in 4:
			assert_bool(Dither.is_primary(Dither.Style.BAYER_2, x, y, 0.5)) \
				.is_equal(Dither.is_primary(Dither.Style.CHECKER, x, y))
	for step: int in 17:
		assert_int(_primary_count(Dither.Style.BAYER_4, step / 16.0)).is_equal(step)
	assert_int(_primary_count(Dither.Style.BAYER_2, 0.25)).is_equal(4)
	assert_int(_primary_count(Dither.Style.SOLID, 0.0)).is_equal(16)


func test_patterns_follow_the_canvas_not_the_stroke() -> void:
	assert_bool(Dither.is_primary(Dither.Style.BAYER_4, 5, 9, 0.3)) \
		.is_equal(Dither.is_primary(Dither.Style.BAYER_4, 1, 1, 0.3))


func test_spray_is_repeatable_and_follows_the_density() -> void:
	var pixels: Array[Vector2i] = Brush.offsets(Brush.Shape.SQUARE, 16)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 42
	var first: Array[Vector2i] = Dither.sprayed(pixels, 0.3, random)
	random.seed = 42
	assert_array(Dither.sprayed(pixels, 0.3, random)).is_equal(first)
	assert_int(first.size()).is_between(50, 110)
	assert_array(Dither.sprayed(pixels, 0.0, random)).is_empty()
	assert_int(Dither.sprayed(pixels, 1.0, random).size()).is_equal(256)


# Pixel-perfect ------------------------------------------------------------------

func test_pixel_perfect_removes_l_corners() -> void:
	# A staircase drawn with sideways and downward steps.
	var stairs: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1),
		Vector2i(2, 2), Vector2i(3, 2)]
	assert_array(PixelPerfect.filter(stairs)).is_equal([Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 2),
		Vector2i(3, 2)])


func test_pixel_perfect_keeps_straight_and_diagonal_lines() -> void:
	var straight: Array[Vector2i] = Bresenham.line(Vector2i(0, 0), Vector2i(9, 0))
	assert_array(PixelPerfect.filter(straight)).is_equal(straight)
	var diagonal: Array[Vector2i] = Bresenham.line(Vector2i(0, 0), Vector2i(7, 3))
	assert_array(PixelPerfect.filter(diagonal)).is_equal(diagonal)


func test_pixel_perfect_while_drawing() -> void:
	var perfect: PixelPerfect = PixelPerfect.new()
	assert_array(perfect.push(Vector2i(0, 0))).is_empty()
	assert_array(perfect.push(Vector2i(0, 0))).is_empty()
	assert_array(perfect.push(Vector2i(1, 0))).is_equal([Vector2i(0, 0)])
	# (1, 0) turns out to be a corner and is never plotted.
	assert_array(perfect.push(Vector2i(1, 1))).is_empty()
	assert_array(perfect.push(Vector2i(2, 1))).is_equal([Vector2i(1, 1)])
	assert_array(perfect.finish()).is_equal([Vector2i(2, 1)])


# Rectangles ---------------------------------------------------------------------

func test_drag_rect() -> void:
	assert_that(Shapes.drag_rect(Vector2i(5, 5), Vector2i(2, 8), false, false)).is_equal(Rect2i(2, 5, 4, 4))
	assert_that(Shapes.drag_rect(Vector2i(0, 0), Vector2i(5, 2), true, false)).is_equal(Rect2i(0, 0, 6, 6))
	assert_that(Shapes.drag_rect(Vector2i(0, 0), Vector2i(-5, 2), true, false)).is_equal(Rect2i(-5, 0, 6, 6))
	assert_that(Shapes.drag_rect(Vector2i(10, 10), Vector2i(12, 11), false, true)).is_equal(Rect2i(8, 9, 5, 3))
	assert_that(Shapes.drag_rect(Vector2i(3, 3), Vector2i(3, 3), false, false)).is_equal(Rect2i(3, 3, 1, 1))


func test_rectangle_outline_and_inside() -> void:
	var rect: Rect2i = Rect2i(0, 0, 6, 5)
	assert_array(_picture_of(Shapes.rectangle_outline(rect, 1), rect)) \
		.is_equal(["######", "#....#", "#....#", "#....#", "######"])
	assert_array(_picture_of(Shapes.rectangle_outline(rect, 2), rect)) \
		.is_equal(["######", "######", "##..##", "######", "######"])
	assert_array(_picture_of(Shapes.rectangle_inside(rect, 2), rect)) \
		.is_equal(["......", "......", "..##..", "......", "......"])
	assert_array(_picture_of(Shapes.rectangle_outline(rect, 3), rect)) \
		.is_equal(["######", "######", "######", "######", "######"])
	assert_array(Shapes.rectangle_inside(rect, 3)).is_empty()


func test_rectangle_parts_never_overlap() -> void:
	for width: int in [1, 2, 3, 7]:
		var rect: Rect2i = Rect2i(3, 4, 17, 11)
		var runs: Array[Rect2i] = Shapes.rectangle_outline(rect, width)
		runs.append_array(Shapes.rectangle_inside(rect, width))
		var cover: Dictionary[Vector2i, int] = _covered(runs)
		assert_int(cover.size()).is_equal(rect.get_area())
		for count: int in cover.values():
			if count != 1:
				fail("width %d covers a pixel twice" % width)


# Ellipses -----------------------------------------------------------------------

func test_ellipse_even_and_odd_sizes() -> void:
	var even: Rect2i = Rect2i(0, 0, 4, 4)
	assert_array(_points_picture(Shapes.ellipse_points(even), even)).is_equal([".##.", "#..#", "#..#", ".##."])
	var odd: Rect2i = Rect2i(0, 0, 5, 5)
	assert_array(_points_picture(Shapes.ellipse_points(odd), odd)) \
		.is_equal([".###.", "#...#", "#...#", "#...#", ".###."])
	var wide: Rect2i = Rect2i(0, 0, 8, 4)
	assert_array(_points_picture(Shapes.ellipse_points(wide), wide)) \
		.is_equal(["..####..", "##....##", "##....##", "..####.."])


func test_ellipses_fill_their_rect_exactly_and_are_symmetric() -> void:
	for size: Vector2i in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 6), Vector2i(2, 2), Vector2i(3, 8),
			Vector2i(16, 9), Vector2i(31, 32), Vector2i(64, 64), Vector2i(100, 7)]:
		var rect: Rect2i = Rect2i(Vector2i(10, 20), size)
		var points: Array[Vector2i] = Shapes.ellipse_points(rect)
		var box: Rect2i = Rect2i(points[0], Vector2i.ZERO)
		for point: Vector2i in points:
			box = box.expand(point)
		box.size += Vector2i.ONE
		assert_that(box).override_failure_message("ellipse %s spans %s" % [size, box]).is_equal(rect)
		var corner_sum: Vector2i = rect.position * 2 + rect.size - Vector2i.ONE
		for point: Vector2i in points:
			if not points.has(Vector2i(corner_sum.x - point.x, point.y)) \
					or not points.has(Vector2i(point.x, corner_sum.y - point.y)):
				fail("ellipse %s is not symmetric at %s" % [size, point])
				break


func test_ellipse_outlines_are_closed() -> void:
	for size: Vector2i in [Vector2i(4, 4), Vector2i(9, 5), Vector2i(20, 33), Vector2i(64, 10)]:
		var points: Array[Vector2i] = Shapes.ellipse_points(Rect2i(Vector2i.ZERO, size))
		for point: Vector2i in points:
			var neighbours: int = 0
			for other: Vector2i in points:
				var step: Vector2i = (other - point).abs()
				if other != point and step.x <= 1 and step.y <= 1:
					neighbours += 1
			if neighbours < 2:
				fail("ellipse %s has a loose end at %s" % [size, point])
				break


func test_filled_ellipse_is_one_run_per_row() -> void:
	var rect: Rect2i = Rect2i(0, 0, 6, 4)
	var runs: Array[Rect2i] = Shapes.ellipse_filled(rect)
	assert_int(runs.size()).is_equal(4)
	assert_array(_picture_of(runs, rect)).is_equal([".####.", "######", "######", ".####."])


func test_thick_ellipse_outline_and_inside_cover_the_ellipse_once() -> void:
	for width: int in [1, 2, 4]:
		var rect: Rect2i = Rect2i(0, 0, 21, 15)
		var runs: Array[Rect2i] = Shapes.ellipse_outline(rect, width)
		runs.append_array(Shapes.ellipse_inside(rect, width))
		var cover: Dictionary[Vector2i, int] = _covered(runs)
		var whole: Dictionary[Vector2i, int] = _covered(Shapes.ellipse_filled(rect))
		assert_int(cover.size()).override_failure_message("width %d" % width).is_equal(whole.size())
		for pixel: Vector2i in cover:
			if cover[pixel] != 1 or not whole.has(pixel):
				fail("width %d: %s covered %d times" % [width, pixel, cover[pixel]])
				break


# Flood fill ---------------------------------------------------------------------

## Rows of digits: a palette index per pixel, '.' for transparent.
func _image(rows: Array[String]) -> Image:
	var indices: PackedInt32Array = PackedInt32Array()
	for row: String in rows:
		for letter: String in row:
			indices.append(IndexImage.EMPTY if letter == "." else letter.to_int())
	return IndexImage.from_indices(indices, Vector2i(rows[0].length(), rows.size()))


func test_contiguous_fill_follows_sides_not_diagonals() -> void:
	var picture: Image = _image(["1112", "1212", "2211", "1111"])
	var runs: Array[Rect2i] = FloodFill.region(picture, Vector2i(0, 0), true)
	assert_array(_picture_of(runs, Rect2i(0, 0, 4, 4))).is_equal(["###.", "#.#.", "..##", "####"])
	# (1, 1) only touches the top-left region by its corners.
	runs = FloodFill.region(_image(["121", "212", "121"]), Vector2i(1, 1), true)
	assert_array(_picture_of(runs, Rect2i(0, 0, 3, 3))).is_equal(["...", ".#.", "..."])


func test_contiguous_fill_finds_winding_regions() -> void:
	var picture: Image = _image(["11111", "22221", "11111", "12222", "11111"])
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(0, 4), true))).is_equal(17)


func test_global_fill_takes_every_matching_pixel() -> void:
	var picture: Image = _image(["1112", "1212", "2211", "1111"])
	var runs: Array[Rect2i] = FloodFill.region(picture, Vector2i(3, 0), false)
	assert_array(_picture_of(runs, Rect2i(0, 0, 4, 4))).is_equal(["...#", ".#.#", "##..", "...."])


func test_transparent_regions_and_tolerance() -> void:
	var picture: Image = _image(["..3", "..4", "596"])
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(0, 0), true))).is_equal(4)
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(2, 0), true, 1))).is_equal(2)
	assert_int(FloodFill.area(FloodFill.region(picture, Vector2i(2, 0), false, 2))).is_equal(3)
	assert_array(FloodFill.region(picture, Vector2i(5, 5), true)).is_empty()


func test_fill_over_a_whole_canvas() -> void:
	var picture: Image = IndexImage.create(Vector2i(300, 200))
	var runs: Array[Rect2i] = FloodFill.region(picture, Vector2i(150, 100), true)
	assert_int(runs.size()).is_equal(200)
	assert_int(FloodFill.area(runs)).is_equal(60000)


# Range gradients ----------------------------------------------------------------

func test_linear_gradient_runs_from_first_to_last() -> void:
	var gradient: RangeGradient = RangeGradient.new(Vector2(0, 0), Vector2(64, 0), 16, 19)
	assert_int(gradient.index_at(Vector2i(0, 5))).is_equal(16)
	assert_int(gradient.index_at(Vector2i(63, 5))).is_equal(19)
	assert_int(gradient.index_at(Vector2i(200, 5))).is_equal(19)
	assert_int(gradient.index_at(Vector2i(-50, 5))).is_equal(16)
	var used: Dictionary[int, bool] = {}
	var previous_average: float = 0.0
	for x: int in range(0, 64, 4):
		var total: int = 0
		for y: int in 4:
			for dx: int in 4:
				var index: int = gradient.index_at(Vector2i(x + dx, y))
				used[index] = true
				total += index
		assert_float(total / 16.0).is_greater_equal(previous_average)
		previous_average = total / 16.0
	assert_array(used.keys()).contains_exactly_in_any_order([16, 17, 18, 19])


func test_reversed_and_radial_gradients() -> void:
	var reversed: RangeGradient = RangeGradient.new(Vector2(0, 0), Vector2(0, 32), 40, 32)
	assert_int(reversed.index_at(Vector2i(3, 0))).is_equal(40)
	assert_int(reversed.index_at(Vector2i(3, 31))).is_equal(32)
	var radial: RangeGradient = RangeGradient.new(Vector2(50, 50), Vector2(80, 50), 0, 3, true)
	assert_int(radial.index_at(Vector2i(49, 49))).is_equal(0)
	assert_int(radial.index_at(Vector2i(50, 90))).is_equal(3)
	assert_int(radial.index_at(Vector2i(10, 50))).is_equal(3)


func test_gradient_with_no_length_uses_the_first_index() -> void:
	assert_int(RangeGradient.new(Vector2(4, 4), Vector2(4, 4), 9, 12).index_at(Vector2i(30, 30))).is_equal(9)


# Symmetry -----------------------------------------------------------------------

func test_symmetry_images() -> void:
	var symmetry: Symmetry = Symmetry.new(Symmetry.Mode.HORIZONTAL, Vector2(8, 8))
	assert_array(symmetry.images(Vector2i(2, 3))).is_equal([Vector2i(2, 3), Vector2i(13, 3)])
	symmetry.mode = Symmetry.Mode.VERTICAL
	assert_array(symmetry.images(Vector2i(2, 3))).is_equal([Vector2i(2, 3), Vector2i(2, 12)])
	symmetry.mode = Symmetry.Mode.BOTH
	assert_array(symmetry.images(Vector2i(2, 3))) \
		.is_equal([Vector2i(2, 3), Vector2i(13, 3), Vector2i(2, 12), Vector2i(13, 12)])
	symmetry.mode = Symmetry.Mode.NONE
	assert_array(symmetry.images(Vector2i(2, 3))).is_equal([Vector2i(2, 3)])


func test_axis_through_a_pixel_middle_mirrors_it_onto_itself() -> void:
	var symmetry: Symmetry = Symmetry.new(Symmetry.Mode.HORIZONTAL, Vector2(7.5, 0))
	assert_array(symmetry.images(Vector2i(7, 1))).is_equal([Vector2i(7, 1)])
	assert_array(symmetry.images(Vector2i(5, 1))).is_equal([Vector2i(5, 1), Vector2i(9, 1)])
	symmetry.axis = Vector2(7.3, 0)
	assert_float(symmetry.axis.x).is_equal(7.5)


func test_centred_symmetry() -> void:
	var symmetry: Symmetry = Symmetry.centred(Symmetry.Mode.BOTH, Vector2i(320, 200))
	assert_array(symmetry.images(Vector2i(0, 0))) \
		.is_equal([Vector2i(0, 0), Vector2i(319, 0), Vector2i(0, 199), Vector2i(319, 199)])


# Wrap ---------------------------------------------------------------------------

func test_wrapped_points() -> void:
	assert_that(Wrap.point(Vector2i(-1, 10), Vector2i(8, 8))).is_equal(Vector2i(7, 2))
	assert_that(Wrap.point(Vector2i(16, -17), Vector2i(8, 8))).is_equal(Vector2i(0, 7))


func test_wrapped_rects_split_at_the_edges() -> void:
	var canvas: Vector2i = Vector2i(10, 10)
	assert_array(Wrap.rect(Rect2i(2, 2, 3, 3), canvas)).is_equal([Rect2i(2, 2, 3, 3)])
	assert_array(Wrap.rect(Rect2i(8, 2, 4, 1), canvas)).is_equal([Rect2i(8, 2, 2, 1), Rect2i(0, 2, 2, 1)])
	assert_int(Wrap.rect(Rect2i(-2, -2, 4, 4), canvas).size()).is_equal(4)
	assert_int(FloodFill.area(Wrap.rect(Rect2i(-2, -2, 4, 4), canvas))).is_equal(16)
	assert_array(Wrap.rect(Rect2i(-50, 3, 99, 1), canvas)).is_equal([Rect2i(0, 3, 10, 1)])


# Brush moves, outlines and snapped lines ------------------------------------------

func test_leading_offsets_cover_what_a_full_stamp_adds() -> void:
	for shape: Brush.Shape in [Brush.Shape.SQUARE, Brush.Shape.ROUND, Brush.Shape.DIAMOND]:
		for size: int in [1, 2, 5, 8]:
			var whole: Array[Vector2i] = Brush.offsets(shape, size)
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, -1), Vector2i(1, 1)]:
				var expected: Array[Vector2i] = []
				for offset: Vector2i in whole:
					if not whole.has(offset + step):
						expected.append(offset)
				assert_array(Brush.leading(shape, size, step)).contains_exactly_in_any_order(expected)
	assert_int(Brush.leading(Brush.Shape.SQUARE, 4, Vector2i(1, 0)).size()).is_equal(4)
	assert_int(Brush.leading(Brush.Shape.SQUARE, 4, Vector2i.ZERO).size()).is_equal(16)
	assert_int(Brush.leading(Brush.Shape.SQUARE, 4, Vector2i(3, 0)).size()).is_equal(16)


func test_brush_outline_follows_pixel_edges() -> void:
	var single: PackedVector2Array = Brush.outline(Brush.Shape.SQUARE, 1)
	assert_int(single.size()).is_equal(8)
	assert_bool(single.has(Vector2(0, 0)) and single.has(Vector2(1, 1))).is_true()
	# A plus has 12 outer edges.
	assert_int(Brush.outline(Brush.Shape.ROUND, 3).size()).is_equal(24)
	assert_int(Brush.outline(Brush.Shape.SQUARE, 4).size()).is_equal(32)


func test_snapped_lines() -> void:
	var from: Vector2i = Vector2i(10, 10)
	assert_that(Bresenham.snapped(from, Vector2i(20, 11))).is_equal(Vector2i(20, 10))
	assert_that(Bresenham.snapped(from, Vector2i(9, 2))).is_equal(Vector2i(10, 2))
	assert_that(Bresenham.snapped(from, Vector2i(15, 4))).is_equal(Vector2i(16, 4))
	assert_that(Bresenham.snapped(from, Vector2i(-1, 15))).is_equal(Vector2i(0, 15))
	assert_that(Bresenham.snapped(from, Vector2i(13, 19))).is_equal(Vector2i(13, 19))
	assert_that(Bresenham.snapped(from, Vector2i(4, 12))).is_equal(Vector2i(4, 12))
	assert_that(Bresenham.snapped(from, from)).is_equal(from)
	# 2:1 lines step evenly: two across for each step down.
	var line: Array[Vector2i] = Bresenham.line(from, Bresenham.snapped(from, Vector2i(18, 14)))
	assert_array(line).is_equal([Vector2i(10, 10), Vector2i(11, 11), Vector2i(12, 11), Vector2i(13, 12),
		Vector2i(14, 12), Vector2i(15, 13), Vector2i(16, 13), Vector2i(17, 14), Vector2i(18, 14)])
