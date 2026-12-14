extends GdUnitTestSuite
## PixelStroke, PixelCommand and UndoStack.


func _document() -> Document:
	return Document.create(Vector2i(32, 32), Palette.grayscale(16))


## Paints the pixels as one stroke and records it.
func _stroke(stack: UndoStack, layer: Layer, pixels: Array[Vector2i], index: int) -> void:
	var stroke: PixelStroke = PixelStroke.new(layer)
	for pixel: Vector2i in pixels:
		stroke.plot(pixel, index)
	var command: PixelCommand = stroke.finish("Test")
	if command != null:
		stack.record(command)


func test_command_covers_only_the_dirty_rect() -> void:
	var layer: Layer = _document().get_layer(0)
	var stroke: PixelStroke = PixelStroke.new(layer)
	stroke.plot(Vector2i(3, 4), 1)
	stroke.plot(Vector2i(6, 2), 1)
	var command: PixelCommand = stroke.finish("Pencil")
	assert_that(command.rect).is_equal(Rect2i(3, 2, 4, 3))
	assert_str(command.label()).is_equal("Pencil")


func test_no_command_when_nothing_changed() -> void:
	var layer: Layer = _document().get_layer(0)
	layer.locked = true
	var stroke: PixelStroke = PixelStroke.new(layer)
	stroke.plot(Vector2i(1, 1), 1)
	assert_object(stroke.finish("Pencil")).is_null()


func test_stroke_tells_views_once_per_segment() -> void:
	var layer: Layer = _document().get_layer(0)
	var rects: Array[Rect2i] = []
	layer.pixels_changed.connect(func(rect: Rect2i) -> void: rects.append(rect))
	var stroke: PixelStroke = PixelStroke.new(layer)
	stroke.plot(Vector2i(1, 1), 1)
	stroke.plot(Vector2i(2, 1), 1)
	stroke.end_segment()
	stroke.plot(Vector2i(5, 5), 1)
	stroke.finish("Pencil")
	assert_array(rects).is_equal([Rect2i(1, 1, 2, 1), Rect2i(5, 5, 1, 1)])


func test_cancel_restores_the_pixels() -> void:
	var layer: Layer = _document().get_layer(0)
	layer.set_pixel(2, 2, 7)
	var before: Image = layer.get_image().duplicate() as Image
	var stroke: PixelStroke = PixelStroke.new(layer)
	stroke.plot(Vector2i(2, 2), 1)
	stroke.plot(Vector2i(9, 9), 1)
	stroke.cancel()
	assert_bool(IndexImage.same(layer.get_image(), before)).is_true()


func test_undo_and_redo_restore_exact_bytes() -> void:
	var document: Document = _document()
	var layer: Layer = document.get_layer(0)
	var stack: UndoStack = UndoStack.new(document)
	var empty: Image = layer.get_image().duplicate() as Image
	_stroke(stack, layer, [Vector2i(0, 0), Vector2i(31, 31)], 5)
	var drawn: Image = layer.get_image().duplicate() as Image
	_stroke(stack, layer, [Vector2i(0, 0)], 9)
	assert_object(stack.undo()).is_not_null()
	assert_bool(IndexImage.same(layer.get_image(), drawn)).is_true()
	stack.undo()
	assert_bool(IndexImage.same(layer.get_image(), empty)).is_true()
	assert_object(stack.undo()).is_null()
	stack.redo()
	assert_bool(IndexImage.same(layer.get_image(), drawn)).is_true()
	stack.redo()
	assert_int(layer.get_index(0, 0)).is_equal(9)
	assert_object(stack.redo()).is_null()


func test_new_steps_drop_the_redo_steps() -> void:
	var document: Document = _document()
	var stack: UndoStack = UndoStack.new(document)
	_stroke(stack, document.get_layer(0), [Vector2i(0, 0)], 1)
	stack.undo()
	assert_bool(stack.can_redo()).is_true()
	_stroke(stack, document.get_layer(0), [Vector2i(1, 1)], 1)
	assert_bool(stack.can_redo()).is_false()


func test_holds_at_least_100_steps_on_the_largest_canvas() -> void:
	var document: Document = Document.create(Vector2i(1024, 1024))
	var layer: Layer = document.get_layer(0)
	var stack: UndoStack = UndoStack.new(document)
	for step: int in 120:
		# A full-width diagonal: a dirty rect of the whole canvas each time.
		var pixels: Array[Vector2i] = Bresenham.line(Vector2i(0, step), Vector2i(1023, 1023 - step))
		_stroke(stack, layer, pixels, step % 2 + 1)
	assert_int(stack.undo_count()).is_equal(120)
	assert_int(stack.weight()).is_less(UndoStack.DEFAULT_BUDGET)


func test_budget_forgets_the_oldest_steps_but_keeps_the_last() -> void:
	var document: Document = _document()
	var stack: UndoStack = UndoStack.new(document)
	for step: int in 10:
		_stroke(stack, document.get_layer(0), [Vector2i(step, step)], 1)
	var one_step: int = stack.weight() / 10
	stack.budget = one_step * 4
	assert_int(stack.undo_count()).is_less_equal(4)
	stack.budget = 0
	assert_int(stack.undo_count()).is_equal(1)


func test_undoing_back_to_the_saved_state_makes_the_document_clean() -> void:
	var document: Document = _document()
	var stack: UndoStack = UndoStack.new(document)
	_stroke(stack, document.get_layer(0), [Vector2i(0, 0)], 1)
	document.mark_saved("user://a.pforge")
	stack.mark_saved()
	_stroke(stack, document.get_layer(0), [Vector2i(1, 1)], 1)
	assert_bool(document.dirty).is_true()
	stack.undo()
	assert_bool(document.dirty).is_false()
	stack.undo()
	assert_bool(document.dirty).is_true()
	stack.redo()
	assert_bool(document.dirty).is_false()


func test_saved_state_lost_among_dropped_redo_steps_stays_dirty() -> void:
	var document: Document = _document()
	var stack: UndoStack = UndoStack.new(document)
	_stroke(stack, document.get_layer(0), [Vector2i(0, 0)], 1)
	stack.mark_saved()
	stack.undo()
	_stroke(stack, document.get_layer(0), [Vector2i(1, 1)], 1)
	stack.undo()
	assert_bool(document.dirty).is_true()


func test_changed_signal() -> void:
	var document: Document = _document()
	var stack: UndoStack = UndoStack.new(document)
	var count: Array[int] = [0]
	stack.changed.connect(func() -> void: count[0] += 1)
	_stroke(stack, document.get_layer(0), [Vector2i(0, 0)], 1)
	stack.undo()
	stack.redo()
	assert_int(count[0]).is_equal(3)
	assert_str(stack.undo_label()).is_equal("Test")
