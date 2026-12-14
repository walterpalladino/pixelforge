extends GdUnitTestSuite


func test_single_point() -> void:
	assert_array(Bresenham.line(Vector2i(3, 4), Vector2i(3, 4))).is_equal([Vector2i(3, 4)])


func test_straight_and_diagonal_lines() -> void:
	assert_array(Bresenham.line(Vector2i(0, 0), Vector2i(3, 0))) \
		.is_equal([Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)])
	assert_array(Bresenham.line(Vector2i(0, 2), Vector2i(0, 0))) \
		.is_equal([Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 0)])
	assert_array(Bresenham.line(Vector2i(0, 0), Vector2i(-2, 2))) \
		.is_equal([Vector2i(0, 0), Vector2i(-1, 1), Vector2i(-2, 2)])


func test_shallow_line_follows_the_nearest_pixels() -> void:
	# A slope of 2/5 has no rounding ties: y = 0, 0.4, 0.8, 1.2, 1.6, 2.
	assert_array(Bresenham.line(Vector2i(0, 0), Vector2i(5, 2))).is_equal(
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 2), Vector2i(5, 2)])


func test_lines_are_connected_and_one_pixel_thin_in_every_direction() -> void:
	var ends: Array[Vector2i] = [Vector2i(17, 3), Vector2i(-9, 14), Vector2i(5, -20), Vector2i(-13, -13),
		Vector2i(0, 7), Vector2i(31, -1), Vector2i(-2, 25)]
	for end: Vector2i in ends:
		var points: Array[Vector2i] = Bresenham.line(Vector2i.ZERO, end)
		assert_that(points[0]).is_equal(Vector2i.ZERO)
		assert_that(points[-1]).is_equal(end)
		assert_int(points.size()).is_equal(maxi(absi(end.x), absi(end.y)) + 1)
		for at: int in range(1, points.size()):
			var step: Vector2i = (points[at] - points[at - 1]).abs()
			if step.x > 1 or step.y > 1 or step == Vector2i.ZERO:
				fail("gap or repeat towards %s at %s" % [end, points[at]])
