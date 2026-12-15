extends GdUnitTestSuite
## The CPU frame compositor (M3-16/17): frames at a time for each direction and
## mode, worked out by hand; layer stacking, switches, the palette blend, and
## indexed frames.

const FORWARD: CycleRange.Direction = CycleRange.Direction.FORWARD
const REVERSE: CycleRange.Direction = CycleRange.Direction.REVERSE
const PING_PONG: CycleRange.Direction = CycleRange.Direction.PING_PONG
const SMOOTH: CycleRange.Mode = CycleRange.Mode.SMOOTH


## Sixteen colours, each easy to tell apart.
func _palette() -> Palette:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in 16:
		colors.append(Color8(index * 16, 255 - index * 16, (index * 70) & 255))
	return Palette.new(colors, "Test")


## An 8×1 document whose pixels hold indices 0..7, with one range 2..5 on the layer
## at 4 steps per second.
func _document(direction: CycleRange.Direction, mode: CycleRange.Mode = CycleRange.Mode.STEP) -> Document:
	var document: Document = Document.create(Vector2i(8, 8), _palette())
	var layer: Layer = document.get_layer(0)
	for x: int in 8:
		layer.set_pixel(x, 0, x)
	layer.cycle_ranges.add(CycleRange.create(2, 5, 4.0, direction, mode))
	return document


## The palette index whose colour each of the first eight pixels shows.
func _shown(document: Document, t: float) -> Array[int]:
	var frame: Image = FrameCompositor.rgba_at(document, t)
	var palette: Palette = document.get_palette()
	var found: Array[int] = []
	for x: int in 8:
		var color: Color = frame.get_pixel(x, 0)
		var match_index: int = -1
		for index: int in palette.size():
			if palette.get_color(index).to_rgba32() == color.to_rgba32():
				match_index = index
		found.append(match_index)
	return found


func test_forward_moves_colours_up_the_range() -> void:
	var document: Document = _document(FORWARD)
	assert_array(_shown(document, 0.0)).is_equal([0, 1, 2, 3, 4, 5, 6, 7])
	# One step: slot 3 shows what slot 2 showed, and the top wraps to the bottom.
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 5, 2, 3, 4, 6, 7])
	assert_array(_shown(document, 0.5)).is_equal([0, 1, 4, 5, 2, 3, 6, 7])
	# Four steps: the loop is back.
	assert_array(_shown(document, 1.0)).is_equal([0, 1, 2, 3, 4, 5, 6, 7])


func test_reverse_moves_colours_down_the_range() -> void:
	var document: Document = _document(REVERSE)
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 3, 4, 5, 2, 6, 7])
	assert_array(_shown(document, 0.75)).is_equal([0, 1, 5, 2, 3, 4, 6, 7])


func test_ping_pong_goes_up_and_back() -> void:
	var document: Document = _document(PING_PONG)
	# Period 2 × (4 − 1) = 6 steps: forward three, back three.
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 5, 2, 3, 4, 6, 7])
	assert_array(_shown(document, 0.75)).is_equal([0, 1, 3, 4, 5, 2, 6, 7])
	assert_array(_shown(document, 1.0)).is_equal([0, 1, 4, 5, 2, 3, 6, 7])
	assert_array(_shown(document, 1.25)).is_equal([0, 1, 5, 2, 3, 4, 6, 7])
	assert_array(_shown(document, 1.5)).is_equal([0, 1, 2, 3, 4, 5, 6, 7])


func test_smooth_blends_towards_the_next_step() -> void:
	var document: Document = _document(FORWARD, SMOOTH)
	var palette: Palette = document.get_palette()
	# 0.3125 s = 1.25 steps: step 1 a quarter of the way to step 2 (weight 64).
	var frame: Image = FrameCompositor.rgba_at(document, 0.3125)
	# Pixel 2 shows 5 at step 1 and 4 at step 2.
	assert_that(frame.get_pixel(2, 0)).is_equal(CycleMath.mix_colors(palette.get_color(5), palette.get_color(4), 64))
	assert_that(frame.get_pixel(3, 0)).is_equal(CycleMath.mix_colors(palette.get_color(2), palette.get_color(5), 64))
	assert_that(frame.get_pixel(0, 0)).is_equal(palette.get_color(0))
	# On a whole step Smooth equals Step.
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 5, 2, 3, 4, 6, 7])


func test_whole_number_mixing() -> void:
	assert_int(CycleMath.weight_of(0.25)).is_equal(64)
	assert_int(CycleMath.weight_of(2.0)).is_equal(CycleMath.WEIGHT_ONE)
	assert_int(CycleMath.mix_channel(223, 0, 128)).is_equal(112)
	assert_int(CycleMath.mix_channel(10, 200, 0)).is_equal(10)
	assert_int(CycleMath.mix_channel(10, 200, 256)).is_equal(200)
	# Every pair of channel values stays within 0–255 at every weight.
	for weight: int in [0, 1, 127, 128, 255, 256]:
		assert_int(CycleMath.mix_channel(255, 255, weight)).is_equal(255)
		assert_int(CycleMath.mix_channel(0, 0, weight)).is_equal(0)


func test_layers_stack_and_switches_count() -> void:
	var document: Document = _document(FORWARD)
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	top.set_pixel(2, 0, 9)
	var frame: Image = FrameCompositor.rgba_at(document, 0.25)
	# The opaque top pixel covers the cycled one; the top layer has no ranges.
	assert_that(frame.get_pixel(2, 0)).is_equal(document.get_palette().get_color(9))
	# Nothing anywhere: transparent.
	assert_float(frame.get_pixel(0, 5).a).is_equal(0.0)
	top.visible = false
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 5, 2, 3, 4, 6, 7])
	# The layer's cycling switch, the whole-document switch, inactive ranges.
	document.get_layer(0).cycling_enabled = false
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 2, 3, 4, 5, 6, 7])
	document.get_layer(0).cycling_enabled = true
	var still: Image = FrameCompositor.rgba_at(document, 0.25, false)
	assert_that(still.get_pixel(2, 0)).is_equal(document.get_palette().get_color(2))
	document.get_layer(0).cycle_ranges.get_range(0).active = false
	assert_array(_shown(document, 0.25)).is_equal([0, 1, 2, 3, 4, 5, 6, 7])


func test_layers_on_the_document_set_use_it() -> void:
	var document: Document = _document(FORWARD)
	var layer: Layer = document.get_layer(0)
	document.cycle_ranges.add(CycleRange.create(0, 1, 4.0, REVERSE))
	layer.use_document_ranges = true
	assert_array(_shown(document, 0.25)).is_equal([1, 0, 2, 3, 4, 5, 6, 7])
	# Reference layers are left out.
	var reference: Layer = document.new_layer("Ref", Layer.Kind.REFERENCE)
	document.add_layer(reference)
	assert_array(_shown(document, 0.25)).is_equal([1, 0, 2, 3, 4, 5, 6, 7])


func test_overlapping_ranges_first_wins() -> void:
	var document: Document = _document(FORWARD)
	document.get_layer(0).cycle_ranges.add(CycleRange.create(4, 7, 4.0, REVERSE))
	# 4 and 5 belong to the first range; 6 and 7 cycle in the second (4..7).
	var shown: Array[int] = _shown(document, 0.25)
	assert_array(shown.slice(0, 6)).is_equal([0, 1, 5, 2, 3, 4])
	assert_array(shown.slice(6, 8)).is_equal([7, 4])


func test_blend_and_cycling_together() -> void:
	var document: Document = _document(FORWARD, SMOOTH)
	var day: Palette = document.get_palette()
	var night: Palette = day.clone()
	night.name = "Night"
	for index: int in night.size():
		night.set_color(index, day.get_color(index).darkened(0.5))
	document.add_palette(night)
	document.palette_blend.add_stop(PaletteBlend.Stop.new(day, 0.0, 1.0))
	document.palette_blend.add_stop(PaletteBlend.Stop.new(night, 0.0, 1.0))
	document.palette_blend.enabled = true
	var t: float = 0.3125
	var palette: PackedColorArray = FrameCompositor.palette_at(document, t)
	# 0.3125 s into a 1-second fade: weight 80 from Day to Night.
	assert_that(palette[0]).is_equal(CycleMath.mix_colors(day.get_color(0), night.get_color(0), 80))
	var frame: Image = FrameCompositor.rgba_at(document, t)
	assert_that(frame.get_pixel(2, 0)).is_equal(CycleMath.mix_colors(palette[5], palette[4], 64))


func test_indexed_frames_hold_the_shown_indices() -> void:
	var document: Document = _document(FORWARD, SMOOTH)
	var frame: Image = FrameCompositor.indexed_at(document, 0.3125)
	assert_int(frame.get_format()).is_equal(IndexImage.FORMAT)
	# Smooth exports as Step: step 1.
	var row: Array[int] = []
	for x: int in 8:
		row.append(IndexImage.get_index(frame, x, 0) if IndexImage.get_coverage(frame, x, 0) > 0 else -1)
	assert_array(row).is_equal([0, 1, 5, 2, 3, 4, 6, 7])
	assert_int(IndexImage.get_coverage(frame, 0, 5)).is_equal(0)
	var warnings: PackedStringArray = FrameCompositor.warnings(document)
	assert_int(warnings.size()).is_equal(1)
	assert_str(warnings[0]).contains("Smooth")
	assert_int(FrameCompositor.warnings(_document(FORWARD)).size()).is_equal(0)


func test_frames_match_the_shader_uniforms() -> void:
	# The canvas gets its uniforms from CycleMath; the compositor reads the same
	# ones, so its colour for an index is the shader's formula on them.
	var document: Document = _document(PING_PONG, SMOOTH)
	var layer: Layer = document.get_layer(0)
	for t: float in [0.0, 0.1, 0.37, 0.8, 1.13, 2.9]:
		var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at(CycleMath.effective_ranges(document, layer), t)
		var colors: PackedColorArray = FrameCompositor.layer_colors(document, layer, t)
		var palette: Palette = document.get_palette()
		for index: int in range(2, 6):
			var current: int = 2 + (index - 2 + uniforms.offsets[0]) % 4
			var next: int = 2 + (index - 2 + uniforms.next_offsets[0]) % 4
			assert_that(colors[index]).is_equal(
				CycleMath.mix_colors(palette.get_color(current), palette.get_color(next), uniforms.weights[0]))
