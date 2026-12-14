extends GdUnitTestSuite
## CanvasArea input handling, fed with synthetic events.

const AREA_SIZE: Vector2 = Vector2(800, 600)


func _area(document_size: Vector2i = Vector2i(100, 50)) -> CanvasArea:
	var area: CanvasArea = auto_free(CanvasArea.new())
	add_child(area)
	area.size = AREA_SIZE
	area.set_document(Document.create(document_size))
	return area


func _button(index: MouseButton, pressed: bool, at: Vector2) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = at
	return event


func _motion(at: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = at
	event.relative = relative
	return event


func _key(pressed: bool) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = CanvasArea.PAN_KEY
	event.pressed = pressed
	return event


func test_new_document_is_fitted_and_centred() -> void:
	var area: CanvasArea = _area()
	assert_int(area.layout.zoom).is_equal(8)
	assert_that(area.canvas.position).is_equal(Vector2(0, 100))
	assert_that(area.canvas.size).is_equal(Vector2(800, 400))


func test_wheel_zooms_around_the_cursor() -> void:
	var area: CanvasArea = _area()
	var zooms: Array[int] = []
	area.zoom_changed.connect(func(zoom: int) -> void: zooms.append(zoom))
	var cursor: Vector2 = Vector2(400, 300)
	var under: Vector2 = area.layout.to_document(cursor)
	area._gui_input(_button(MOUSE_BUTTON_WHEEL_DOWN, true, cursor))
	assert_int(area.layout.zoom).is_equal(6)
	assert_float(area.layout.to_document(cursor).distance_to(under)).is_less(0.2)
	area._gui_input(_button(MOUSE_BUTTON_WHEEL_UP, true, cursor))
	area._gui_input(_button(MOUSE_BUTTON_WHEEL_UP, true, cursor))
	assert_array(zooms).is_equal([6, 8, 10])
	assert_that(area.canvas.size).is_equal(Vector2(1000, 500))


func test_middle_drag_pans() -> void:
	var area: CanvasArea = _area()
	var before: Vector2 = area.canvas.position
	area._gui_input(_button(MOUSE_BUTTON_MIDDLE, true, Vector2(100, 100)))
	area._gui_input(_motion(Vector2(130, 90), Vector2(30, -10)))
	area._gui_input(_button(MOUSE_BUTTON_MIDDLE, false, Vector2(130, 90)))
	area._gui_input(_motion(Vector2(200, 200), Vector2(70, 110)))
	assert_that(area.canvas.position).is_equal(before + Vector2(30, -10))
	assert_bool(area.panning).is_false()


func test_space_and_left_drag_pans() -> void:
	var area: CanvasArea = _area()
	var before: Vector2 = area.canvas.position
	area._unhandled_key_input(_key(true))
	area._gui_input(_button(MOUSE_BUTTON_LEFT, true, Vector2(100, 100)))
	assert_bool(area.panning).is_true()
	area._gui_input(_motion(Vector2(90, 120), Vector2(-10, 20)))
	area._gui_input(_button(MOUSE_BUTTON_LEFT, false, Vector2(90, 120)))
	area._unhandled_key_input(_key(false))
	assert_that(area.canvas.position).is_equal(before + Vector2(-10, 20))
	assert_bool(area.panning).is_false()


func test_left_drag_without_space_does_not_pan() -> void:
	var area: CanvasArea = _area()
	var before: Vector2 = area.canvas.position
	area._gui_input(_button(MOUSE_BUTTON_LEFT, true, Vector2(100, 100)))
	area._gui_input(_motion(Vector2(150, 150), Vector2(50, 50)))
	assert_bool(area.panning).is_false()
	assert_that(area.canvas.position).is_equal(before)


func test_cursor_reports_the_document_pixel() -> void:
	var area: CanvasArea = _area()
	var seen: Array[String] = []
	area.cursor_moved.connect(func(pixel: Vector2i, inside: bool) -> void:
		seen.append("%s %s" % [pixel, inside]))
	area._gui_input(_motion(Vector2(17, 109), Vector2.ZERO))
	area._gui_input(_motion(Vector2(17, 50), Vector2.ZERO))
	assert_array(seen).is_equal(["(2, 1) true", "(2, -7) false"])
	assert_that(area.screen_to_pixel(Vector2(799, 499))).is_equal(Vector2i(99, 49))


func test_document_pixel_aspect_stretches_the_canvas() -> void:
	var area: CanvasArea = _area(Vector2i(100, 100))
	area.canvas.document.pixel_aspect = 2.0
	assert_that(area.canvas.size).is_equal(Vector2(100, 100) * Vector2(2 * area.layout.zoom, area.layout.zoom))
	area.set_aspect_correction(false)
	assert_that(area.canvas.size.x).is_equal(area.canvas.size.y)


func test_fit_waits_for_a_size() -> void:
	var area: CanvasArea = auto_free(CanvasArea.new())
	add_child(area)
	area.size = Vector2.ZERO
	area.set_document(Document.create(Vector2i(100, 50)))
	area.size = AREA_SIZE
	assert_int(area.layout.zoom).is_equal(8)
