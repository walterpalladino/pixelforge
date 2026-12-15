extends SceneTree
## Renders layers through CanvasView and the layer shader, and reads the pixels back:
## every one of the 256 indices, transparency between layers, and cycling.
## Needs a real screen, so it is not part of run_tests.sh:
##   "$GODOT_BIN" --path . --script res://tools/check_layer_shader.gd

const SIDE: int = 16

var _viewport: SubViewport
var _canvas: CanvasView
var _wrong: int = 0
var _checked: int = 0


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in 256:
		colors.append(Color8(index, 255 - index, (index * 37) & 255))
	var document: Document = Document.create(Vector2i(SIDE, SIDE), Palette.new(colors))
	var bottom: Layer = document.get_layer(0)
	for index: int in 256:
		bottom.set_pixel(index % SIDE, index / SIDE, index)
	bottom.mark_changed(Rect2i(0, 0, SIDE, SIDE))
	# The top layer covers only the first row, with index 255.
	var top: Layer = document.new_layer("Top")
	for x: int in SIDE:
		top.set_pixel(x, 0, 255)
	document.add_layer(top)

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(SIDE, SIDE)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_canvas = CanvasView.new()
	_canvas.set_document(document)
	_canvas.size = Vector2(SIDE, SIDE)
	_viewport.add_child(_canvas)
	root.add_child(_viewport)

	# Plain lookup: row 0 shows the top layer, the rest the bottom one.
	var shown: Image = await _render()
	for index: int in 256:
		var expected: Color = colors[255] if index < SIDE else colors[index]
		_expect(shown, index, expected, "index %d" % index)

	# Cycling on the bottom layer: indices 16..19 shifted by 1, so 16 shows 17's colour.
	var view: LayerView = _canvas.get_layer_view(bottom)
	view.set_cycling(PackedInt32Array([16]), PackedInt32Array([19]), PackedInt32Array([1]),
		PackedInt32Array([1]), PackedInt32Array([0]))
	shown = await _render()
	for index: int in range(16, 24):
		var source: int = 16 + (index - 16 + 1) % 4 if index <= 19 else index
		_expect(shown, index, colors[source], "cycled index %d" % index)

	# Smooth: halfway between offset 0 and offset 1.
	view.set_cycling(PackedInt32Array([16]), PackedInt32Array([19]), PackedInt32Array([0]),
		PackedInt32Array([1]), PackedInt32Array([128]))
	shown = await _render()
	_expect(shown, 16, CycleMath.mix_colors(colors[16], colors[17], 128), "smooth index 16", 0)

	# Hiding the top layer shows the bottom layer's first row.
	top.visible = false
	shown = await _render()
	for index: int in SIDE:
		_expect(shown, index, colors[index], "uncovered index %d" % index)

	# Tile mode: 3×3 copies, each showing the whole bottom layer.
	view.clear_cycling()
	_canvas.set_tiles(3)
	_viewport.size = Vector2i(SIDE * 3, SIDE * 3)
	_canvas.size = Vector2(SIDE * 3, SIDE * 3)
	shown = await _render()
	for tile: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2)]:
		for index: int in range(0, 256, 17):
			_checked += 1
			var at: Vector2i = tile * SIDE + Vector2i(index % SIDE, index / SIDE)
			var got: Color = shown.get_pixel(at.x, at.y)
			if got.to_rgba32() != colors[index].to_rgba32():
				_wrong += 1
				printerr("tile %s index %d: expected %s, got %s" % [tile, index, colors[index].to_html(false),
					got.to_html(false)])

	print("Layer shader: %d pixels checked, %d wrong." % [_checked, _wrong])
	quit(1 if _wrong > 0 else 0)


func _render() -> Image:
	_canvas.flush()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _expect(shown: Image, index: int, expected: Color, what: String, tolerance: int = 0) -> void:
	_checked += 1
	var got: Color = shown.get_pixel(index % SIDE, index / SIDE)
	var off: int = maxi(absi(got.r8 - expected.r8), maxi(absi(got.g8 - expected.g8), absi(got.b8 - expected.b8)))
	if off > tolerance:
		_wrong += 1
		printerr("%s: expected %s, got %s" % [what, expected.to_html(false), got.to_html(false)])
