extends SceneTree
## Gate M3 (M3-G): paused and scrubbed frames are identical to playback at the
## same time, and every frame the canvas draws is the CPU compositor's frame.
##
## A document with three layers, every direction and mode, the document's set and
## a palette blend is drawn by CanvasView in a SubViewport, driven by a CycleClock
## the way the main screen drives it. Then:
## 1. playback: the clock plays in real time; each drawn frame is captured with the
##    time it was drawn at and compared with FrameCompositor.rgba_at() at that time;
## 2. scrub: paused, the clock is moved to each recorded time in shuffled order; the
##    drawn frame must equal the one playback drew, bit for bit;
## 3. step: frame steps from 0 and rewind land on whole frames that match;
## 4. cycling off (Tab): the canvas equals the compositor with cycling off;
## 5. the loop: the compositor's frame at t and at t + loop length are the same.
## Needs a real screen, so it is not part of run_tests.sh: see run_gpu_checks.sh.
##   "$GODOT_BIN" --path . --script res://tools/check_m3_gate.gd

const SIZE: Vector2i = Vector2i(48, 24)
const PLAYED_FRAMES: int = 90
const STEPPED_FRAMES: int = 30

var _viewport: SubViewport
var _canvas: CanvasView
var _clock: CycleClock
var _document: Document
var _frames: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_document = _make_document()
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_canvas = CanvasView.new()
	_canvas.size = Vector2(SIZE)
	_viewport.add_child(_canvas)
	_canvas.set_document(_document)
	_clock = CycleClock.new()
	root.add_child(_clock)
	_clock.time_changed.connect(_canvas.set_cycle_time)
	_clock.enabled_changed.connect(_canvas.set_cycling_enabled)

	# 1. Playback in real time.
	var played_times: PackedFloat64Array = PackedFloat64Array()
	var played: Array[Image] = []
	_clock.play()
	for frame: int in PLAYED_FRAMES:
		await RenderingServer.frame_post_draw
		# Read straight after drawing: the clock moves again only in the next frame.
		var t: float = _clock.time
		var shown: Image = _viewport.get_texture().get_image()
		played_times.append(t)
		played.append(shown)
		_compare(shown, FrameCompositor.rgba_at(_document, t), "playback t=%.4f" % t)
	_clock.pause()
	var distinct: Dictionary[float, bool] = {}
	for t: float in played_times:
		distinct[t] = true
	if distinct.size() < PLAYED_FRAMES / 2:
		_fail("playback drew only %d different times in %d frames" % [distinct.size(), PLAYED_FRAMES])

	# 2. Scrub back to every played time, in shuffled order.
	var order: Array[int] = []
	for at: int in played.size():
		order.append(at)
	seed(7)
	order.shuffle()
	for at: int in order:
		_clock.time = played_times[at]
		var shown: Image = await _render()
		_compare(shown, played[at], "scrub to t=%.4f" % played_times[at])

	# 3. Frame steps from 0, then rewind.
	_clock.rewind()
	for frame: int in STEPPED_FRAMES:
		_clock.step_frame(1)
		var t: float = _clock.time
		if absf(t - float(frame + 1) / CycleMath.FRAME_RATE) > 0.000001:
			_fail("step %d landed on t=%.6f" % [frame + 1, t])
		_compare(await _render(), FrameCompositor.rgba_at(_document, t), "step to frame %d" % (frame + 1))
	_clock.rewind()
	_compare(await _render(), FrameCompositor.rgba_at(_document, 0.0), "rewind")

	# 4. Cycling off.
	_clock.time = 1.234
	_clock.enabled = false
	_compare(await _render(), FrameCompositor.rgba_at(_document, 1.234, false), "cycling off")
	_clock.enabled = true

	# 5. The loop length loops.
	var loop: CycleMath.LoopLength = CycleMath.loop_length(CycleMath.ranges_in_use(_document),
		CycleMath.blend_seconds(_document))
	if loop.frames != 120 or loop.capped or loop.rounded:
		_fail("the gate document's loop should be exactly 120 frames: %d %s" % [loop.frames, loop.warning()])
	var seconds: float = float(loop.frames) / CycleMath.FRAME_RATE
	for frame: int in [0, 7, 45, 133]:
		var t: float = float(frame) / CycleMath.FRAME_RATE
		_compare(FrameCompositor.rgba_at(_document, t + seconds), FrameCompositor.rgba_at(_document, t),
			"loop of %d frames at frame %d" % [loop.frames, frame])

	print("Gate M3: %d frames compared (%d pixels each), %d differ." % [_frames, SIZE.x * SIZE.y, _failures])
	print("Gate M3: %s" % ("PASSED" if _failures == 0 else "FAILED"))
	quit(1 if _failures > 0 else 0)


## Three layers: every direction and mode, a layer on the document set, a palette
## blend. Speeds are picked so every range and the blend loop in 1 or 2 seconds:
## the whole loop is 120 frames.
func _make_document() -> Document:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in 64:
		colors.append(Color8((index * 53) & 255, (index * 97 + 31) & 255, (index * 29 + 7) & 255))
	var document: Document = Document.create(SIZE, Palette.new(colors, "Day"))
	var night: Palette = document.get_palette().clone()
	night.name = "Night"
	for index: int in night.size():
		night.set_color(index, Color8((index * 11) & 255, (index * 3) & 255, 255 - index * 3))
	document.add_palette(night)
	document.palette_blend.add_stop(PaletteBlend.Stop.new(document.get_palette(), 0.25, 0.75))
	document.palette_blend.add_stop(PaletteBlend.Stop.new(night, 0.5, 0.5))
	document.palette_blend.enabled = true

	var bottom: Layer = document.get_layer(0)
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			bottom.set_pixel(x, y, (x + y * 3) % 64)
	bottom.cycle_ranges.add(CycleRange.create(4, 19, 8.0, CycleRange.Direction.FORWARD, CycleRange.Mode.SMOOTH))
	bottom.cycle_ranges.add(CycleRange.create(30, 34, 4.0, CycleRange.Direction.PING_PONG, CycleRange.Mode.SMOOTH))
	bottom.cycle_ranges.add(CycleRange.create(36, 39, 2.0, CycleRange.Direction.REVERSE, CycleRange.Mode.STEP))
	# Overlaps the first range, which wins on 10..19.
	bottom.cycle_ranges.add(CycleRange.create(10, 25, 8.0, CycleRange.Direction.FORWARD, CycleRange.Mode.STEP))

	var middle: Layer = document.new_layer("Middle")
	document.add_layer(middle)
	for y: int in range(4, 12):
		for x: int in range(6, 30):
			middle.set_pixel(x, y, 40 + (x + y) % 20)
	middle.use_document_ranges = true
	document.cycle_ranges.add(CycleRange.create(44, 59, 16.0, CycleRange.Direction.REVERSE, CycleRange.Mode.STEP))
	document.cycle_ranges.add(CycleRange.create(40, 43, 3.0, CycleRange.Direction.PING_PONG, CycleRange.Mode.STEP))

	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	for x: int in SIZE.x:
		top.set_pixel(x, SIZE.y - 3, 60 + x % 4)
	top.cycle_ranges.add(CycleRange.create(60, 63, 4.0, CycleRange.Direction.FORWARD, CycleRange.Mode.SMOOTH))
	# A hidden layer must not show.
	var hidden: Layer = document.new_layer("Hidden")
	document.add_layer(hidden)
	hidden.get_image().fill(Color(5.0 / 255.0, 1.0, 0.0))
	hidden.mark_changed(Rect2i(Vector2i.ZERO, SIZE))
	hidden.visible = false
	return document


func _render() -> Image:
	_canvas.flush()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


## RGB of every pixel, and opaque against transparent, must agree.
func _compare(shown: Image, expected: Image, what: String) -> void:
	_frames += 1
	var different: int = 0
	var first: String = ""
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var a: Color = shown.get_pixel(x, y)
			var b: Color = expected.get_pixel(x, y)
			var same: bool = (a.a8 > 0) == (b.a8 > 0) \
				and (b.a8 == 0 or (a.r8 == b.r8 and a.g8 == b.g8 and a.b8 == b.b8))
			if not same:
				different += 1
				if first.is_empty():
					first = "(%d, %d): %s, expected %s" % [x, y, a.to_html(), b.to_html()]
	if different > 0:
		_fail("%s: %d pixels differ, first %s" % [what, different, first])


func _fail(problem: String) -> void:
	_failures += 1
	printerr(problem)
