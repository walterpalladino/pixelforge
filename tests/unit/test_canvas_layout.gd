extends GdUnitTestSuite


func _layout(document_size: Vector2i = Vector2i(320, 200), zoom: int = 1) -> CanvasLayout:
	var layout: CanvasLayout = CanvasLayout.new()
	layout.document_size = document_size
	layout.zoom = zoom
	return layout


func test_zoom_is_clamped_to_1_and_32() -> void:
	var layout: CanvasLayout = _layout()
	layout.zoom = 0
	assert_int(layout.zoom).is_equal(1)
	layout.zoom = 64
	assert_int(layout.zoom).is_equal(32)


func test_zoom_steps() -> void:
	assert_int(CanvasLayout.stepped_zoom(1, 1)).is_equal(2)
	assert_int(CanvasLayout.stepped_zoom(4, 1)).is_equal(5)
	assert_int(CanvasLayout.stepped_zoom(8, -1)).is_equal(6)
	assert_int(CanvasLayout.stepped_zoom(32, 1)).is_equal(32)
	assert_int(CanvasLayout.stepped_zoom(1, -1)).is_equal(1)
	# Between steps: 7 goes in to 8 and out to 6.
	assert_int(CanvasLayout.stepped_zoom(7, 1)).is_equal(8)
	assert_int(CanvasLayout.stepped_zoom(7, -1)).is_equal(6)


func test_screen_and_document_points_convert_both_ways() -> void:
	var layout: CanvasLayout = _layout(Vector2i(320, 200), 4)
	layout.offset = Vector2(10, 20)
	assert_that(layout.to_pixel(Vector2(10, 20))).is_equal(Vector2i(0, 0))
	assert_that(layout.to_pixel(Vector2(13.9, 23.9))).is_equal(Vector2i(0, 0))
	assert_that(layout.to_pixel(Vector2(14, 24))).is_equal(Vector2i(1, 1))
	assert_that(layout.to_pixel(Vector2(9, 19))).is_equal(Vector2i(-1, -1))
	assert_that(layout.to_screen(Vector2(5, 6))).is_equal(Vector2(30, 44))
	assert_that(layout.to_document(layout.to_screen(Vector2(7.5, 3.25)))).is_equal(Vector2(7.5, 3.25))


func test_canvas_sits_on_whole_pixels() -> void:
	var layout: CanvasLayout = _layout(Vector2i(10, 10), 2)
	layout.offset = Vector2(10.4, 20.6)
	assert_that(layout.canvas_rect()).is_equal(Rect2(10, 21, 20, 20))
	assert_that(layout.to_pixel(Vector2(10, 21))).is_equal(Vector2i(0, 0))


func test_wide_pixels_stretch_x_and_tall_pixels_stretch_y() -> void:
	var layout: CanvasLayout = _layout(Vector2i(160, 200), 2)
	layout.pixel_aspect = 2.0
	assert_that(layout.pixel_size()).is_equal(Vector2(4, 2))
	assert_that(layout.to_pixel(Vector2(7.9, 1))).is_equal(Vector2i(1, 0))
	layout.pixel_aspect = 0.5
	assert_that(layout.pixel_size()).is_equal(Vector2(2, 4))
	layout.aspect_correction = false
	assert_that(layout.pixel_size()).is_equal(Vector2(2, 2))


func test_zooming_keeps_the_point_under_the_cursor() -> void:
	var layout: CanvasLayout = _layout(Vector2i(320, 200), 1)
	layout.offset = Vector2(100, 50)
	var anchor: Vector2 = Vector2(250, 130)
	var under: Vector2 = layout.to_document(anchor)
	for steps: int in [1, 1, 3, -2, 5, -9]:
		layout.zoom_step(steps, anchor)
		assert_float(layout.to_document(anchor).distance_to(under)).is_less(1.0 / layout.zoom)


func test_fit_picks_the_largest_step_that_fits_and_centres() -> void:
	var layout: CanvasLayout = _layout(Vector2i(320, 200))
	layout.fit_in(Vector2(1000, 700))
	assert_int(layout.zoom).is_equal(3)
	assert_that(layout.canvas_rect()).is_equal(Rect2(20, 50, 960, 600))


func test_fit_counts_the_pixel_aspect() -> void:
	var layout: CanvasLayout = _layout(Vector2i(160, 200))
	layout.pixel_aspect = 2.0
	assert_int(layout.fit_zoom(Vector2(1000, 1000))).is_equal(3)


func test_fit_never_goes_below_1() -> void:
	assert_int(_layout(Vector2i(1024, 1024)).fit_zoom(Vector2(100, 100))).is_equal(1)


func test_some_of_the_canvas_always_stays_visible() -> void:
	var layout: CanvasLayout = _layout(Vector2i(100, 100), 2)
	layout.offset = Vector2(5000, -5000)
	layout.keep_visible(Vector2(800, 600))
	var rect: Rect2 = layout.canvas_rect()
	assert_float(rect.position.x).is_equal(800 - CanvasLayout.MIN_VISIBLE)
	assert_float(rect.end.y).is_equal(CanvasLayout.MIN_VISIBLE)
