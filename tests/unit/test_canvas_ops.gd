extends GdUnitTestSuite
## CanvasOps, Document.set_canvas and the undoable canvas operations.


## A 3×2 picture of indices 1..6, row by row.
func _picture() -> Image:
	return IndexImage.from_indices(PackedInt32Array([1, 2, 3, 4, 5, 6]), Vector2i(3, 2))


func _indices(picture: Image) -> Array:
	return Array(IndexImage.to_indices(picture))


const E: int = IndexImage.EMPTY


func test_flips() -> void:
	assert_array(_indices(CanvasOps.flipped(_picture(), true))).is_equal([3, 2, 1, 6, 5, 4])
	assert_array(_indices(CanvasOps.flipped(_picture(), false))).is_equal([4, 5, 6, 1, 2, 3])


func test_rotations() -> void:
	var clockwise: Image = CanvasOps.rotated(_picture(), true)
	assert_that(clockwise.get_size()).is_equal(Vector2i(2, 3))
	assert_array(_indices(clockwise)).is_equal([4, 1, 5, 2, 6, 3])
	assert_array(_indices(CanvasOps.rotated(_picture(), false))).is_equal([3, 6, 2, 5, 1, 4])
	assert_bool(IndexImage.same(CanvasOps.rotated(clockwise, false), _picture())).is_true()


func test_operations_leave_the_original_alone() -> void:
	var picture: Image = _picture()
	CanvasOps.flipped(picture, true)
	CanvasOps.rotated(picture, true)
	CanvasOps.resized(picture, Vector2i(9, 9), Vector2i.ZERO)
	assert_bool(IndexImage.same(picture, _picture())).is_true()


func test_growing_keeps_the_anchor_and_adds_transparent_pixels() -> void:
	var top_left: Image = CanvasOps.resized(_picture(), Vector2i(4, 3), Vector2i(-1, -1))
	assert_array(_indices(top_left)).is_equal([1, 2, 3, E, 4, 5, 6, E, E, E, E, E])
	var bottom_right: Image = CanvasOps.resized(_picture(), Vector2i(4, 3), Vector2i(1, 1))
	assert_array(_indices(bottom_right)).is_equal([E, E, E, E, E, 1, 2, 3, E, 4, 5, 6])


func test_shrinking_cuts_around_the_anchor() -> void:
	var centre: Image = CanvasOps.resized(_picture(), Vector2i(1, 1), Vector2i.ZERO)
	assert_array(_indices(centre)).is_equal([2])
	var right: Image = CanvasOps.resized(_picture(), Vector2i(2, 2), Vector2i(1, 0))
	assert_array(_indices(right)).is_equal([2, 3, 5, 6])


func test_odd_centring_rounds_toward_zero() -> void:
	assert_that(CanvasOps.placement(Vector2i(3, 2), Vector2i(6, 5), Vector2i.ZERO)).is_equal(Vector2i(1, 1))
	assert_that(CanvasOps.placement(Vector2i(3, 2), Vector2i(1, 1), Vector2i.ZERO)).is_equal(Vector2i(-1, 0))


func test_growing_then_shrinking_gives_back_the_picture() -> void:
	for anchor: Vector2i in [Vector2i(-1, -1), Vector2i.ZERO, Vector2i(1, 1), Vector2i(0, 1)]:
		var grown: Image = CanvasOps.resized(_picture(), Vector2i(4, 5), anchor)
		assert_bool(IndexImage.same(CanvasOps.resized(grown, Vector2i(3, 2), anchor), _picture())) \
			.override_failure_message("anchor %s" % anchor).is_true()


func test_set_canvas_checks_every_picture() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var sizes: Array[Vector2i] = []
	document.size_changed.connect(func(size: Vector2i) -> void: sizes.append(size))
	assert_bool(document.set_canvas(Vector2i(4, 4), [] as Array[Image])).is_false()
	assert_bool(document.set_canvas(Vector2i(16, 8), [IndexImage.create(Vector2i(8, 8))] as Array[Image])).is_false()
	assert_bool(document.set_canvas(Vector2i(16, 8), [IndexImage.create(Vector2i(16, 8))] as Array[Image])).is_true()
	assert_that(document.size).is_equal(Vector2i(16, 8))
	assert_that(document.get_layer(0).get_size()).is_equal(Vector2i(16, 8))
	assert_array(sizes).is_equal([Vector2i(16, 8)])
	assert_object(document.new_layer().get_size()).is_equal(Vector2i(16, 8))


# Session operations -------------------------------------------------------------

## An 8×8 document whose bottom layer holds index x + 8y + 1 at (x, y), with a
## locked top layer holding one pixel at (0, 0).
func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(8, 8))
	var indices: PackedInt32Array = PackedInt32Array()
	for at: int in 64:
		indices.append(at + 1)
	document.get_layer(0).set_image(IndexImage.from_indices(indices, Vector2i(8, 8)))
	var top: Layer = document.new_layer("Top")
	top.set_pixel(0, 0, 99)
	top.locked = true
	document.add_layer(top)
	document.mark_saved("")
	return EditorSession.new(document)


func _bottom(session: EditorSession) -> Layer:
	return session.document.get_layer(0)


func test_flip_changes_every_layer_including_locked_ones_and_undoes() -> void:
	var session: EditorSession = _session()
	var original: Image = _bottom(session).get_image().duplicate() as Image
	assert_bool(session.flip_canvas(true)).is_true()
	assert_int(_bottom(session).get_index(0, 0)).is_equal(8)
	assert_int(_bottom(session).get_index(7, 1)).is_equal(9)
	assert_int(session.document.get_layer(1).get_index(7, 0)).is_equal(99)
	assert_str(session.undo_stack.undo_label()).is_equal("Flip Horizontal")
	session.undo()
	assert_bool(IndexImage.same(_bottom(session).get_image(), original)).is_true()
	assert_bool(session.document.dirty).is_false()


func test_rotate_swaps_the_size_and_the_pixel_aspect() -> void:
	var session: EditorSession = _session()
	session.resize_canvas(Vector2i(16, 8), Vector2i(-1, -1))
	session.document.pixel_aspect = 2.0
	session.rotate_canvas(true)
	assert_that(session.document.size).is_equal(Vector2i(8, 16))
	assert_float(session.document.pixel_aspect).is_equal(0.5)
	# Clockwise: the top-left pixel goes to the top-right.
	assert_int(_bottom(session).get_index(7, 0)).is_equal(1)
	session.undo()
	assert_that(session.document.size).is_equal(Vector2i(16, 8))
	assert_float(session.document.pixel_aspect).is_equal(2.0)
	session.redo()
	assert_that(session.document.get_layer(1).get_size()).is_equal(Vector2i(8, 16))


func test_resize_undoes_and_redoes() -> void:
	var session: EditorSession = _session()
	var original: Image = _bottom(session).get_image().duplicate() as Image
	assert_bool(session.resize_canvas(Vector2i(12, 10), Vector2i(1, 1))).is_true()
	assert_that(session.document.size).is_equal(Vector2i(12, 10))
	assert_int(_bottom(session).get_index(4, 2)).is_equal(1)
	assert_bool(_bottom(session).is_opaque(0, 0)).is_false()
	session.undo()
	assert_that(session.document.size).is_equal(Vector2i(8, 8))
	assert_bool(IndexImage.same(_bottom(session).get_image(), original)).is_true()
	session.redo()
	assert_that(_bottom(session).get_size()).is_equal(Vector2i(12, 10))


func test_resize_refuses_bad_or_unchanged_sizes() -> void:
	var session: EditorSession = _session()
	assert_bool(session.resize_canvas(Vector2i(8, 8), Vector2i.ZERO)).is_false()
	assert_bool(session.resize_canvas(Vector2i(2000, 8), Vector2i.ZERO)).is_false()
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_scaling_copies_the_nearest_pixels() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([1, 2, 3, 4]), Vector2i(2, 2))
	picture.set_pixel(1, 1, IndexImage.encode(0, IndexImage.TRANSPARENT))
	var doubled: Image = CanvasOps.scaled(picture, Vector2i(4, 4))
	assert_that(doubled.get_size()).is_equal(Vector2i(4, 4))
	for y: int in 4:
		for x: int in 4:
			assert_object(doubled.get_pixel(x, y)).is_equal(picture.get_pixel(x >> 1, y >> 1))
	# Halving gives the original back; the original is left alone.
	assert_bool(IndexImage.same(CanvasOps.scaled(doubled, Vector2i(2, 2)), picture)).is_true()
	assert_that(picture.get_size()).is_equal(Vector2i(2, 2))
	# Indices are never blended.
	var odd: Image = CanvasOps.scaled(picture, Vector2i(3, 5))
	for y: int in 5:
		for x: int in 3:
			assert_array([1, 2, 3, 0]).contains([IndexImage.get_index(odd, x, y)])


func test_scale_image_stretches_every_layer_in_one_undo_step() -> void:
	var session: EditorSession = _session()
	var original: Image = _bottom(session).get_image().duplicate() as Image
	assert_bool(session.scale_image(Vector2i(16, 24))).is_true()
	assert_that(session.document.size).is_equal(Vector2i(16, 24))
	assert_int(_bottom(session).get_index(1, 2)).is_equal(1)
	assert_int(_bottom(session).get_index(15, 23)).is_equal(64)
	# Locked layers too, as with the other canvas operations.
	assert_int(session.document.get_layer(1).get_index(1, 2)).is_equal(99)
	assert_str(session.undo_stack.undo_label()).is_equal("Scale Image")
	session.undo()
	assert_that(session.document.size).is_equal(Vector2i(8, 8))
	assert_bool(IndexImage.same(_bottom(session).get_image(), original)).is_true()
	assert_bool(session.scale_image(Vector2i(8, 8))).is_false()
	assert_bool(session.scale_image(Vector2i(4000, 8))).is_false()


func test_preset_is_kept_only_while_the_size_matches() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	session.new_document(Vector2i(256, 192), CanvasPreset.find(&"zx_spectrum"))
	session.flip_canvas(false)
	assert_str(session.document.preset_id).is_equal("zx_spectrum")
	session.rotate_canvas(true)
	assert_str(session.document.preset_id).is_empty()
	session.undo()
	assert_str(session.document.preset_id).is_equal("zx_spectrum")


func test_tile_mode_wraps_strokes() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	session.tile_mode = true
	session.press(Vector2i(6, 3), Tool.Ink.PRIMARY)
	session.release(Vector2i(9, 3), Tool.Ink.PRIMARY)
	var layer: Layer = session.get_active_layer()
	for x: int in [6, 7, 0, 1]:
		assert_bool(layer.is_opaque(x, 3)).override_failure_message("x %d" % x).is_true()
	session.press(Vector2i(-1, -1), Tool.Ink.PRIMARY)
	session.release(Vector2i(-1, -1), Tool.Ink.PRIMARY)
	assert_bool(layer.is_opaque(7, 7)).is_true()
	session.undo()
	session.undo()
	assert_bool(layer.is_opaque(0, 3)).is_false()


func test_without_tile_mode_strokes_are_clipped() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	session.press(Vector2i(6, 3), Tool.Ink.PRIMARY)
	session.release(Vector2i(9, 3), Tool.Ink.PRIMARY)
	assert_bool(session.get_active_layer().is_opaque(0, 3)).is_false()
