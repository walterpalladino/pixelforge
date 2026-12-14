extends GdUnitTestSuite
## Layer operations, their undo, merging and layer thumbnails.


func _session() -> EditorSession:
	return EditorSession.new(Document.create(Vector2i(8, 8), Palette.grayscale(16)))


func _names(session: EditorSession) -> Array[String]:
	var names: Array[String] = []
	for layer: Layer in session.document.get_layers():
		names.append(layer.name)
	return names


## Rows of a layer: '.' for transparent, else the index in hex.
func _rows(layer: Layer, width: int, height: int = 1) -> Array[String]:
	var rows: Array[String] = []
	for y: int in height:
		var row: String = ""
		for x: int in width:
			row += "%x" % layer.get_index(x, y) if layer.is_opaque(x, y) else "."
		rows.append(row)
	return rows


func _paint(layer: Layer, row: String, y: int = 0) -> void:
	for x: int in row.length():
		if row[x] != ".":
			layer.set_pixel(x, y, row[x].hex_to_int())


# Model and raster ---------------------------------------------------------------

func test_set_layers_replaces_the_list_in_one_step() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var first: Layer = document.get_layer(0)
	var second: Layer = document.new_layer("Second")
	var signals: Array[int] = [0]
	document.layers_changed.connect(func() -> void: signals[0] += 1)
	assert_bool(document.set_layers([second, first])).is_true()
	assert_int(signals[0]).is_equal(1)
	assert_int(document.index_of(second)).is_equal(0)
	# Removed layers no longer report to the document.
	document.set_layers([second])
	var seen: Array[Layer] = []
	document.layer_pixels_changed.connect(func(layer: Layer, _rect: Rect2i) -> void: seen.append(layer))
	first.mark_changed(Rect2i(0, 0, 1, 1))
	second.mark_changed(Rect2i(0, 0, 1, 1))
	assert_array(seen).is_equal([second])
	assert_bool(document.set_layers([second, second])).is_false()
	assert_bool(document.set_layers([Layer.new(Vector2i(9, 8))])).is_false()


func test_composite_puts_opaque_pixels_on_top() -> void:
	var lower: Image = IndexImage.from_indices(PackedInt32Array([1, 2, IndexImage.EMPTY, IndexImage.EMPTY]),
		Vector2i(4, 1))
	var upper: Image = IndexImage.from_indices(PackedInt32Array([IndexImage.EMPTY, 7, 0, IndexImage.EMPTY]),
		Vector2i(4, 1))
	var merged: Image = Composite.over(lower, upper)
	assert_array(Array(IndexImage.to_indices(merged))).is_equal([1, 7, 0, IndexImage.EMPTY])
	assert_array(Array(IndexImage.to_indices(lower))).is_equal([1, 2, IndexImage.EMPTY, IndexImage.EMPTY])
	var top: Image = IndexImage.from_indices(PackedInt32Array([5, IndexImage.EMPTY, IndexImage.EMPTY, 3]),
		Vector2i(4, 1))
	assert_array(Array(IndexImage.to_indices(Composite.flatten([lower, upper, top])))).is_equal([5, 7, 0, 3])


func test_layer_thumbnails() -> void:
	var document: Document = Document.create(Vector2i(64, 32), Palette.grayscale(16))
	var layer: Layer = document.get_layer(0)
	layer.set_pixel(0, 0, 15)
	var thumbnail: Image = Thumbnail.of_layer(document, layer, Vector2i(36, 36))
	assert_that(thumbnail.get_size()).is_equal(Vector2i(36, 18))
	assert_that(thumbnail.get_pixel(0, 0)).is_equal(Color.WHITE)
	assert_float(thumbnail.get_pixel(10, 10).a).is_equal(0.0)
	var reference: Layer = document.new_layer("Ref", Layer.Kind.REFERENCE)
	var picture: Image = Image.create_empty(200, 100, false, Image.FORMAT_RGB8)
	picture.fill(Color.RED)
	reference.reference_image = picture
	var shown: Image = Thumbnail.of_layer(document, reference, Vector2i(36, 36))
	assert_that(shown.get_size()).is_equal(Vector2i(36, 18))
	assert_that(shown.get_pixel(5, 5)).is_equal(Color.RED)


# Add, duplicate, delete, move ---------------------------------------------------

func test_add_puts_a_named_layer_above_the_active_one() -> void:
	var session: EditorSession = _session()
	assert_str(session.add_layer()).is_empty()
	assert_array(_names(session)).is_equal(["Background", "Layer 2"])
	assert_str(session.get_active_layer().name).is_equal("Layer 2")
	session.set_active_layer(session.document.get_layer(0))
	session.add_layer()
	assert_array(_names(session)).is_equal(["Background", "Layer 3", "Layer 2"])
	assert_bool(session.undo()).is_true()
	assert_array(_names(session)).is_equal(["Background", "Layer 2"])
	assert_str(session.get_active_layer().name).is_equal("Background")
	assert_bool(session.redo()).is_true()
	assert_str(session.get_active_layer().name).is_equal("Layer 3")


func test_duplicate_copies_pixels_and_settings() -> void:
	var session: EditorSession = _session()
	var original: Layer = session.get_active_layer()
	_paint(original, "123")
	original.alpha_lock = true
	session.duplicate_layer()
	var copy: Layer = session.get_active_layer()
	assert_object(copy).is_not_same(original)
	assert_str(copy.name).is_equal("Background copy")
	assert_array(_rows(copy, 4)).is_equal(["123."])
	assert_bool(copy.alpha_lock).is_true()
	copy.alpha_lock = false
	copy.set_pixel(3, 0, 9)
	assert_array(_rows(original, 4)).is_equal(["123."])


func test_delete_keeps_one_layer_and_undo_brings_it_back() -> void:
	var session: EditorSession = _session()
	assert_str(session.delete_layer()).is_equal(EditorSession.PROBLEM_LAST)
	session.add_layer()
	session.add_layer()
	var middle: Layer = session.document.get_layer(1)
	_paint(middle, "77")
	session.set_active_layer(middle)
	assert_str(session.delete_layer()).is_empty()
	assert_array(_names(session)).is_equal(["Background", "Layer 3"])
	assert_str(session.get_active_layer().name).is_equal("Background")
	session.undo()
	assert_object(session.document.get_layer(1)).is_same(middle)
	assert_object(session.get_active_layer()).is_same(middle)
	assert_array(_rows(middle, 2)).is_equal(["77"])


func test_move_reorders_and_undoes() -> void:
	var session: EditorSession = _session()
	session.add_layer()
	session.add_layer()
	assert_str(session.move_layer(2, 0)).is_empty()
	assert_array(_names(session)).is_equal(["Layer 3", "Background", "Layer 2"])
	assert_str(session.move_layer(0, 3)).is_not_empty()
	assert_str(session.move_layer(1, 1)).is_not_empty()
	session.undo()
	assert_array(_names(session)).is_equal(["Background", "Layer 2", "Layer 3"])


func test_thirty_two_layers_at_most() -> void:
	var session: EditorSession = _session()
	for count: int in 31:
		assert_str(session.add_layer()).is_empty()
	assert_int(session.document.layer_count()).is_equal(Document.MAX_LAYERS)
	assert_str(session.add_layer()).is_equal(EditorSession.PROBLEM_FULL)
	assert_str(session.duplicate_layer()).is_equal(EditorSession.PROBLEM_FULL)
	assert_str(session.add_reference_layer(Image.create_empty(4, 4, false, Image.FORMAT_RGB8), "R")) \
		.is_equal(EditorSession.PROBLEM_FULL)
	assert_bool(EditorSession.PROBLEM_FULL.contains(str(Document.MAX_LAYERS))).is_true()


func test_no_layer_operations_during_a_stroke() -> void:
	var session: EditorSession = _session()
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_str(session.add_layer()).is_equal(EditorSession.PROBLEM_BUSY)
	assert_str(session.flatten_visible()).is_equal(EditorSession.PROBLEM_BUSY)
	session.release(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_int(session.document.layer_count()).is_equal(1)


# Merge and flatten --------------------------------------------------------------

func test_merge_down() -> void:
	var session: EditorSession = _session()
	var lower: Layer = session.get_active_layer()
	_paint(lower, "11..")
	session.add_layer()
	var upper: Layer = session.get_active_layer()
	_paint(upper, ".2.2")
	assert_str(session.merge_down()).is_empty()
	assert_int(session.document.layer_count()).is_equal(1)
	assert_object(session.get_active_layer()).is_same(lower)
	assert_array(_rows(lower, 4)).is_equal(["12.2"])
	assert_int(session.undo_stack.undo_count()).is_equal(2)
	session.undo()
	assert_array(_rows(lower, 4)).is_equal(["11.."])
	assert_object(session.get_active_layer()).is_same(upper)
	session.redo()
	assert_array(_rows(lower, 4)).is_equal(["12.2"])


func test_merge_down_refusals() -> void:
	var session: EditorSession = _session()
	assert_str(session.merge_down()).is_not_empty()
	session.add_layer()
	var upper: Layer = session.get_active_layer()
	upper.visible = false
	assert_str(session.merge_down()).contains("Show")
	upper.visible = true
	session.document.get_layer(0).locked = true
	assert_str(session.merge_down()).contains("Unlock")
	session.document.get_layer(0).locked = false
	session.add_reference_layer(Image.create_empty(4, 4, false, Image.FORMAT_RGB8), "Ref")
	assert_str(session.merge_down()).contains("pixel layers")
	assert_int(session.document.layer_count()).is_equal(3)


func test_flatten_merges_visible_pixel_layers_into_the_lowest() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	var bottom: Layer = document.get_layer(0)
	_paint(bottom, "1111")
	session.add_layer()
	var hidden: Layer = session.get_active_layer()
	_paint(hidden, "9999")
	hidden.visible = false
	session.add_reference_layer(Image.create_empty(4, 4, false, Image.FORMAT_RGB8), "Ref")
	session.add_layer()
	_paint(session.get_active_layer(), ".2..")
	session.add_layer()
	_paint(session.get_active_layer(), "..3.")
	assert_str(session.flatten_visible()).is_empty()
	assert_array(_names(session)).is_equal(["Background", "Layer 2", "Ref", ])
	assert_array(_rows(bottom, 4)).is_equal(["1231"])
	assert_object(session.get_active_layer()).is_same(bottom)
	session.undo()
	assert_int(document.layer_count()).is_equal(5)
	assert_array(_rows(bottom, 4)).is_equal(["1111"])
	assert_str(_session().flatten_visible()).contains("two or more")


# Rename, solo, reference --------------------------------------------------------

func test_rename_is_an_undo_step() -> void:
	var session: EditorSession = _session()
	var layer: Layer = session.get_active_layer()
	assert_str(session.rename_layer(layer, "  Sky ")).is_empty()
	assert_str(layer.name).is_equal("Sky")
	assert_str(session.rename_layer(layer, "   ")).is_not_empty()
	assert_str(session.undo_stack.undo_label()).is_equal("Rename Layer")
	session.undo()
	assert_str(layer.name).is_equal("Background")


func test_solo_shows_one_layer_then_all() -> void:
	var session: EditorSession = _session()
	session.add_layer()
	session.add_layer()
	var middle: Layer = session.document.get_layer(1)
	session.solo_layer(middle)
	var shown: Array[bool] = []
	for layer: Layer in session.document.get_layers():
		shown.append(layer.visible)
	assert_array(shown).is_equal([false, true, false])
	session.solo_layer(middle)
	for layer: Layer in session.document.get_layers():
		assert_bool(layer.visible).is_true()
	# Solo on a hidden layer shows it alone.
	middle.visible = false
	session.solo_layer(middle)
	assert_bool(middle.visible).is_true()
	assert_bool(session.document.get_layer(0).visible).is_false()
	assert_int(session.undo_stack.undo_count()).is_equal(2)


func test_reference_layers_show_a_picture_and_take_no_paint() -> void:
	var session: EditorSession = _session()
	var picture: Image = Image.create_empty(30, 20, false, Image.FORMAT_RGB8)
	picture.fill(Color.BLUE)
	assert_str(session.add_reference_layer(picture, "Photo")).is_empty()
	var reference: Layer = session.get_active_layer()
	assert_int(reference.kind).is_equal(Layer.Kind.REFERENCE)
	assert_int(reference.reference_image.get_format()).is_equal(Image.FORMAT_RGBA8)
	assert_that(reference.reference_image.get_size()).is_equal(Vector2i(30, 20))
	assert_bool(reference.is_paintable()).is_false()
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.release(Vector2i(4, 4), Tool.Ink.PRIMARY)
	assert_bool(reference.is_opaque(1, 1)).is_false()
	assert_str(session.add_reference_layer(null, "Broken")).is_not_empty()
	# The thumbnail of the saved file leaves reference layers out.
	assert_float(Thumbnail.of(session.document).get_pixel(0, 0).a).is_equal(0.0)


func test_undo_budget_counts_removed_layers() -> void:
	var session: EditorSession = _session()
	session.add_layer()
	var before: int = session.undo_stack.weight()
	session.delete_layer()
	assert_int(session.undo_stack.weight() - before).is_greater_equal(8 * 8 * 2)
