extends GdUnitTestSuite


func test_size_is_clamped_to_8_and_1280() -> void:
	assert_that(Document.new(Vector2i(2, 2000)).size).is_equal(Vector2i(8, 1280))
	assert_bool(Document.is_valid_size(Vector2i(1280, 512))).is_true()
	assert_bool(Document.is_valid_size(Vector2i(1024, 768))).is_true()
	assert_bool(Document.is_valid_size(Vector2i(7, 100))).is_false()


func test_create_makes_one_clean_background_layer() -> void:
	var document: Document = Document.create(Vector2i(320, 200))
	assert_int(document.layer_count()).is_equal(1)
	assert_str(document.get_layer(0).name).is_equal("Background")
	assert_that(document.get_layer(0).get_size()).is_equal(Vector2i(320, 200))
	assert_bool(document.dirty).is_false()


func test_holds_at_most_32_layers() -> void:
	var document: Document = Document.new(Vector2i(8, 8))
	for at: int in Document.MAX_LAYERS:
		assert_bool(document.add_layer(document.new_layer())).is_true()
	assert_bool(document.add_layer(document.new_layer())).is_false()
	assert_int(document.layer_count()).is_equal(32)


func test_refuses_layers_of_another_size_or_twice() -> void:
	var document: Document = Document.new(Vector2i(8, 8))
	assert_bool(document.add_layer(Layer.new(Vector2i(16, 8)))).is_false()
	var layer: Layer = document.new_layer()
	assert_bool(document.add_layer(layer)).is_true()
	assert_bool(document.add_layer(layer)).is_false()


func test_layers_are_stored_bottom_first() -> void:
	var document: Document = Document.new(Vector2i(8, 8))
	var bottom: Layer = document.new_layer("Bottom")
	var top: Layer = document.new_layer("Top")
	var middle: Layer = document.new_layer("Middle")
	document.add_layer(bottom)
	document.add_layer(top)
	document.add_layer(middle, 1)
	assert_array(document.get_layers()).is_equal([bottom, middle, top])
	assert_bool(document.move_layer(2, 0)).is_true()
	assert_array(document.get_layers()).is_equal([top, bottom, middle])
	assert_object(document.remove_layer(1)).is_same(bottom)
	assert_int(document.index_of(bottom)).is_equal(-1)


func test_layer_signals_are_forwarded_with_the_layer() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var layer: Layer = document.get_layer(0)
	var seen: Array[String] = []
	document.layer_pixels_changed.connect(func(from: Layer, rect: Rect2i) -> void:
		seen.append("pixels %s %s" % [from == layer, rect]))
	document.layer_properties_changed.connect(func(from: Layer) -> void:
		seen.append("properties %s" % (from == layer)))
	document.layer_ranges_changed.connect(func(from: Layer) -> void:
		seen.append("ranges %s" % (from == layer)))
	layer.set_pixel(1, 1, 1)
	layer.mark_changed(Rect2i(1, 1, 1, 1))
	layer.visible = false
	layer.cycle_ranges.add(CycleRange.create(0, 1))
	assert_array(seen).is_equal(["pixels true [P: (1, 1), S: (1, 1)]", "properties true", "ranges true"])


func test_removed_layers_are_no_longer_forwarded() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var layer: Layer = document.remove_layer(0)
	var count: Array[int] = [0]
	document.layer_properties_changed.connect(func(_from: Layer) -> void: count[0] += 1)
	layer.visible = false
	assert_int(count[0]).is_equal(0)


func test_content_changes_make_it_dirty_and_saving_cleans_it() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var states: Array[bool] = []
	document.dirty_changed.connect(func(dirty: bool) -> void: states.append(dirty))
	document.get_layer(0).name = "Renamed"
	assert_bool(document.dirty).is_true()
	document.mark_saved("user://test.pforge")
	assert_bool(document.dirty).is_false()
	assert_str(document.file_path).is_equal("user://test.pforge")
	document.get_palette().set_color(0, Color.RED)
	document.mark_saved("user://test.pforge")
	document.cycle_ranges.add(CycleRange.create(0, 1))
	document.mark_saved("user://test.pforge")
	document.background_index = 3
	assert_array(states).is_equal([true, false, true, false, true, false, true])


func test_primary_and_secondary_indices_do_not_make_it_dirty() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	document.primary_index = 5
	document.secondary_index = 6
	assert_bool(document.dirty).is_false()
	assert_int(document.primary_index).is_equal(5)


func test_indices_stay_inside_the_palette() -> void:
	var document: Document = Document.create(Vector2i(8, 8), Palette.grayscale(16))
	document.primary_index = 99
	assert_int(document.primary_index).is_equal(15)
	document.secondary_index = 12
	document.background_index = 10
	document.get_palette().resize(4)
	assert_int(document.primary_index).is_equal(3)
	assert_int(document.secondary_index).is_equal(3)
	assert_int(document.background_index).is_equal(3)


func test_pixel_aspect_is_clamped() -> void:
	var document: Document = Document.new()
	document.pixel_aspect = 0.0
	assert_float(document.pixel_aspect).is_equal(Document.MIN_PIXEL_ASPECT)
	document.pixel_aspect = 0.83
	assert_float(document.pixel_aspect).is_equal_approx(0.83, 0.0001)


func test_palettes_for_blending() -> void:
	var day: Palette = Palette.grayscale(4, "Day")
	var night: Palette = Palette.grayscale(4, "Night")
	var document: Document = Document.create(Vector2i(8, 8), day)
	assert_bool(document.add_palette(night)).is_true()
	assert_bool(document.add_palette(night)).is_false()
	document.active_palette = 1
	assert_object(document.get_palette()).is_same(night)
	assert_object(document.remove_palette(0)).is_same(day)
	assert_object(document.get_palette()).is_same(night)
	assert_object(document.remove_palette(0)).override_failure_message("last palette").is_null()


func test_edits_to_inactive_palettes_are_reported() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var night: Palette = Palette.grayscale(4, "Night")
	document.add_palette(night)
	var count: Array[int] = [0]
	document.palette_changed.connect(func() -> void: count[0] += 1)
	night.set_color(0, Color.BLUE)
	assert_int(count[0]).is_equal(1)
