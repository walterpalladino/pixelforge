extends GdUnitTestSuite


func _layer() -> Layer:
	return Layer.new(Vector2i(8, 8), "Test")


func test_new_layers_are_transparent_rg8() -> void:
	var layer: Layer = _layer()
	assert_int(layer.get_image().get_format()).is_equal(Image.FORMAT_RG8)
	assert_that(layer.get_size()).is_equal(Vector2i(8, 8))
	assert_bool(layer.is_opaque(3, 3)).is_false()
	assert_int(layer.kind).is_equal(Layer.Kind.PIXEL)


func test_set_pixel_writes_index_and_coverage() -> void:
	var layer: Layer = _layer()
	assert_bool(layer.set_pixel(2, 3, 200)).is_true()
	assert_int(layer.get_index(2, 3)).is_equal(200)
	assert_int(layer.get_coverage(2, 3)).is_equal(255)
	assert_bool(layer.set_pixel(2, 3, 200)).override_failure_message("unchanged pixel").is_false()


func test_erasing_clears_the_index_too() -> void:
	var layer: Layer = _layer()
	layer.set_pixel(1, 1, 42)
	assert_bool(layer.set_pixel(1, 1, 42, 0)).is_true()
	assert_int(layer.get_index(1, 1)).is_equal(0)
	assert_bool(IndexImage.same(layer.get_image(), _layer().get_image())).is_true()


func test_out_of_bounds_writes_are_ignored() -> void:
	var layer: Layer = _layer()
	assert_bool(layer.set_pixel(-1, 0, 1)).is_false()
	assert_bool(layer.set_pixel(8, 0, 1)).is_false()


func test_locked_layers_refuse_writes() -> void:
	var layer: Layer = _layer()
	layer.locked = true
	assert_bool(layer.set_pixel(0, 0, 5)).is_false()
	assert_bool(layer.is_opaque(0, 0)).is_false()


func test_text_and_reference_layers_cannot_be_painted() -> void:
	for kind: Layer.Kind in [Layer.Kind.TEXT, Layer.Kind.REFERENCE]:
		var layer: Layer = Layer.new(Vector2i(8, 8), "Other", kind)
		assert_bool(layer.set_pixel(0, 0, 5)).is_false()


func test_alpha_lock_paints_only_on_opaque_pixels() -> void:
	var layer: Layer = _layer()
	layer.set_pixel(0, 0, 5)
	layer.alpha_lock = true
	assert_bool(layer.set_pixel(1, 0, 6)).is_false()
	assert_bool(layer.set_pixel(0, 0, 6)).is_true()
	assert_int(layer.get_index(0, 0)).is_equal(6)
	assert_bool(layer.set_pixel(0, 0, 6, 0)).override_failure_message("erase under alpha lock").is_false()
	assert_bool(layer.is_opaque(0, 0)).is_true()


func test_mark_changed_emits_the_rect_inside_the_layer() -> void:
	var layer: Layer = _layer()
	var rects: Array[Rect2i] = []
	layer.pixels_changed.connect(func(rect: Rect2i) -> void: rects.append(rect))
	layer.mark_changed(Rect2i(6, 6, 5, 5))
	layer.mark_changed(Rect2i(20, 20, 2, 2))
	assert_array(rects).is_equal([Rect2i(6, 6, 2, 2)])


func test_property_changes_emit_once() -> void:
	var layer: Layer = _layer()
	var count: Array[int] = [0]
	layer.properties_changed.connect(func() -> void: count[0] += 1)
	layer.visible = false
	layer.visible = false
	layer.locked = true
	layer.alpha_lock = true
	layer.use_document_ranges = true
	layer.cycling_enabled = false
	layer.name = "Renamed"
	assert_int(count[0]).is_equal(6)


func test_range_edits_emit_ranges_changed() -> void:
	var layer: Layer = _layer()
	var count: Array[int] = [0]
	layer.ranges_changed.connect(func() -> void: count[0] += 1)
	layer.cycle_ranges.add(CycleRange.create(0, 3))
	layer.cycle_ranges.get_range(0).speed = 2.0
	assert_int(count[0]).is_equal(2)


func test_set_image_needs_rg8_of_the_same_size() -> void:
	var layer: Layer = _layer()
	assert_bool(layer.set_image(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))).is_false()
	assert_bool(layer.set_image(IndexImage.create(Vector2i(4, 4)))).is_false()
	assert_bool(layer.set_image(IndexImage.create(Vector2i(8, 8)))).is_true()


func test_clone_is_deep() -> void:
	var layer: Layer = _layer()
	layer.set_pixel(0, 0, 9)
	layer.cycle_ranges.add(CycleRange.create(0, 3))
	layer.alpha_lock = true
	var copy: Layer = layer.clone()
	assert_bool(IndexImage.same(copy.get_image(), layer.get_image())).is_true()
	assert_bool(copy.cycle_ranges.equals(layer.cycle_ranges)).is_true()
	assert_bool(copy.alpha_lock).is_true()
	copy.alpha_lock = false
	copy.set_pixel(0, 0, 10)
	copy.cycle_ranges.get_range(0).speed = 1.0
	assert_int(layer.get_index(0, 0)).is_equal(9)
	assert_bool(copy.cycle_ranges.equals(layer.cycle_ranges)).is_false()
