extends GdUnitTestSuite
## The CycleClock (play, pause, step, scrub, the cycling switch) and the canvas
## uniforms it drives.


func _clock() -> CycleClock:
	return auto_free(CycleClock.new())


func _count(view: LayerView) -> int:
	var count: int = view.get_shader_material().get_shader_parameter("range_count")
	return count


func _offsets(view: LayerView) -> Array:
	var offsets: PackedInt32Array = view.get_shader_material().get_shader_parameter("range_offset")
	return Array(offsets)


## A document whose bottom layer cycles 0–3 forward at 1 step/s.
func _document() -> Document:
	var document: Document = Document.create(Vector2i(8, 8))
	document.get_layer(0).cycle_ranges.add(CycleRange.create(0, 3, 1.0))
	return document


func _canvas(document: Document) -> CanvasView:
	var canvas: CanvasView = auto_free(CanvasView.new())
	canvas.set_document(document)
	return canvas


func test_scrub_clamps_and_signals() -> void:
	var clock: CycleClock = _clock()
	var seen: Array[float] = []
	clock.time_changed.connect(func(t: float) -> void: seen.append(t))
	clock.time = 2.5
	clock.time = 2.5
	clock.time = -1.0
	assert_array(seen).is_equal([2.5, 0.0])
	assert_float(clock.time).is_equal(0.0)


func test_play_advances_only_while_playing() -> void:
	var clock: CycleClock = _clock()
	clock.advance(1.0)
	assert_float(clock.time).is_equal(0.0)
	clock.play()
	assert_bool(clock.playing).is_true()
	assert_bool(clock.is_processing()).is_true()
	clock.advance(0.25)
	clock.advance(0.25)
	assert_float(clock.time).is_equal(0.5)
	clock.pause()
	clock.advance(1.0)
	assert_float(clock.time).is_equal(0.5)
	assert_bool(clock.is_processing()).is_false()
	clock.toggle_playing()
	assert_bool(clock.playing).is_true()


func test_step_frame_pauses_and_lands_on_frames() -> void:
	var clock: CycleClock = _clock()
	clock.play()
	clock.advance(0.026)
	clock.step_frame()
	assert_bool(clock.playing).is_false()
	assert_int(clock.frame).is_equal(2)
	assert_float(clock.time).is_equal(2.0 / 60.0)
	clock.step_frame(-5)
	assert_float(clock.time).is_equal(0.0)
	clock.step_frame(60)
	assert_float(clock.time).is_equal(1.0)
	clock.rewind()
	assert_float(clock.time).is_equal(0.0)


func test_canvas_shows_the_offsets_for_the_time() -> void:
	var document: Document = _document()
	var canvas: CanvasView = _canvas(document)
	var view: LayerView = canvas.get_layer_views()[0]
	assert_int(_count(view)).is_equal(1)
	assert_int(_offsets(view)[0]).is_equal(0)
	canvas.set_cycle_time(1.0)
	assert_int(_offsets(view)[0]).is_equal(3)
	canvas.set_cycle_time(2.5)
	assert_int(_offsets(view)[0]).is_equal(2)


func test_canvas_follows_range_and_switch_changes() -> void:
	var document: Document = _document()
	var canvas: CanvasView = _canvas(document)
	var layer: Layer = document.get_layer(0)
	var view: LayerView = canvas.get_layer_views()[0]
	canvas.set_cycle_time(1.0)
	layer.cycle_ranges.get_range(0).direction = CycleRange.Direction.REVERSE
	assert_int(_offsets(view)[0]).is_equal(1)
	layer.cycling_enabled = false
	assert_int(_count(view)).is_equal(0)
	layer.cycling_enabled = true
	canvas.set_cycling_enabled(false)
	assert_int(_count(view)).is_equal(0)
	canvas.set_cycling_enabled(true)
	# Switching to the document set, then editing that set.
	layer.use_document_ranges = true
	assert_int(_count(view)).is_equal(0)
	document.cycle_ranges.add(CycleRange.create(4, 9, 1.0))
	assert_int(_count(view)).is_equal(1)
	assert_int(_offsets(view)[0]).is_equal(5)
	# A new layer starts at the current time.
	var second: Layer = document.new_layer("Two")
	second.cycle_ranges.add(CycleRange.create(0, 1, 1.0))
	document.add_layer(second)
	assert_int(_offsets(canvas.get_layer_view(second))[0]).is_equal(1)


func test_paused_and_scrubbed_frames_match_playback() -> void:
	var document: Document = _document()
	document.get_layer(0).cycle_ranges.add(CycleRange.create(10, 17, 7.0, CycleRange.Direction.PING_PONG,
		CycleRange.Mode.SMOOTH))
	var played: CanvasView = _canvas(document)
	var scrubbed: CanvasView = _canvas(document)
	var clock: CycleClock = _clock()
	clock.time_changed.connect(played.set_cycle_time)
	clock.play()
	for frame: int in 83:
		clock.advance(1.0 / 60.0)
	clock.pause()
	scrubbed.set_cycle_time(clock.time)
	var a: ShaderMaterial = played.get_layer_views()[0].get_shader_material()
	var b: ShaderMaterial = scrubbed.get_layer_views()[0].get_shader_material()
	for uniform: String in ["range_count", "range_start", "range_end", "range_offset", "range_next_offset", "range_weight"]:
		assert_that(a.get_shader_parameter(uniform)).override_failure_message(uniform) \
			.is_equal(b.get_shader_parameter(uniform))


func test_main_screen_drives_the_canvas_and_rewinds_for_new_documents() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	screen.clock.time = 3.0
	assert_float(screen.canvas_area.canvas.get_cycle_time()).is_equal(3.0)
	screen.clock.enabled = false
	screen.session.new_document(Vector2i(16, 16))
	assert_float(screen.clock.time).is_equal(0.0)
	assert_float(screen.canvas_area.canvas.get_cycle_time()).is_equal(0.0)
