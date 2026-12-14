extends GdUnitTestSuite
## CanvasView and LayerView wiring. What the shader draws needs a real screen:
## see tools/check_layer_shader.gd.


func _canvas(document: Document) -> CanvasView:
	var canvas: CanvasView = auto_free(CanvasView.new())
	add_child(canvas)
	canvas.set_document(document)
	return canvas


func _names(canvas: CanvasView) -> Array[String]:
	var found: Array[String] = []
	for view: LayerView in canvas.get_layer_views():
		found.append(view.layer.name)
	return found


func test_one_view_per_layer_in_stacking_order() -> void:
	var document: Document = Document.create(Vector2i(16, 8))
	document.add_layer(document.new_layer("Top"))
	var canvas: CanvasView = _canvas(document)
	assert_array(_names(canvas)).is_equal(["Background", "Top"])
	assert_that(canvas.custom_minimum_size).is_equal(Vector2(16, 8))


func test_follows_added_moved_and_removed_layers() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var canvas: CanvasView = _canvas(document)
	var middle: Layer = document.new_layer("Middle")
	document.add_layer(middle)
	document.add_layer(document.new_layer("Top"))
	document.move_layer(2, 0)
	assert_array(_names(canvas)).is_equal(["Top", "Background", "Middle"])
	var view: LayerView = canvas.get_layer_view(middle)
	document.remove_layer(2)
	assert_array(_names(canvas)).is_equal(["Top", "Background"])
	assert_object(canvas.get_layer_view(middle)).is_null()
	assert_bool(view.is_queued_for_deletion()).is_true()


func test_layer_views_share_the_palette_texture() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	document.add_layer(document.new_layer("Top"))
	var canvas: CanvasView = _canvas(document)
	for view: LayerView in canvas.get_layer_views():
		var shader_material: ShaderMaterial = view.material as ShaderMaterial
		assert_object(shader_material.get_shader_parameter("palette_a")).is_same(canvas.palette_texture.texture)
	var views: Array[LayerView] = canvas.get_layer_views()
	assert_object(views[0].material).is_not_same(views[1].material)


func test_pixel_changes_upload_once_per_frame() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var canvas: CanvasView = _canvas(document)
	var layer: Layer = document.get_layer(0)
	var view: LayerView = canvas.get_layer_view(layer)
	layer.set_pixel(0, 0, 1)
	layer.mark_changed(Rect2i(0, 0, 1, 1))
	layer.set_pixel(1, 0, 1)
	layer.mark_changed(Rect2i(1, 0, 1, 1))
	assert_bool(view.upload_pending).is_true()
	canvas.flush()
	assert_bool(view.upload_pending).is_false()


func test_hidden_layers_hide_their_view() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var canvas: CanvasView = _canvas(document)
	document.get_layer(0).visible = false
	assert_bool(canvas.get_layer_views()[0].visible).is_false()


func test_cycling_uniforms_default_to_none_and_pad_to_eight() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var view: LayerView = _canvas(document).get_layer_views()[0]
	var shader_material: ShaderMaterial = view.get_shader_material()
	var count: int = shader_material.get_shader_parameter("range_count")
	assert_int(count).is_equal(0)
	view.set_cycling(PackedInt32Array([4]), PackedInt32Array([7]), PackedInt32Array([1]),
		PackedInt32Array([2]), PackedFloat32Array([0.5]))
	count = shader_material.get_shader_parameter("range_count")
	var starts: PackedInt32Array = shader_material.get_shader_parameter("range_start")
	assert_int(count).is_equal(1)
	assert_array(Array(starts)).is_equal([4, 0, 0, 0, 0, 0, 0, 0])


func test_reference_layers_show_their_picture_without_the_shader() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var reference: Layer = document.new_layer("Trace", Layer.Kind.REFERENCE)
	reference.reference_image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	reference.reference_opacity = 0.25
	document.add_layer(reference)
	var view: LayerView = _canvas(document).get_layer_view(reference)
	assert_object(view.material).is_null()
	assert_float(view.self_modulate.a).is_equal(0.25)
	assert_that(view.texture.get_size()).is_equal(Vector2(4, 4))


func test_switching_documents_drops_the_old_views() -> void:
	var canvas: CanvasView = _canvas(Document.create(Vector2i(8, 8)))
	var other: Document = Document.create(Vector2i(32, 16))
	other.add_layer(other.new_layer("Second"))
	canvas.set_document(other)
	assert_array(_names(canvas)).is_equal(["Background", "Second"])
	canvas.set_document(null)
	assert_int(canvas.get_layer_views().size()).is_equal(0)
