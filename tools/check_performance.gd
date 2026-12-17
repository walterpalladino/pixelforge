extends SceneTree
## M6-15 performance check: the whole main screen (canvas, 1× preview, layer
## thumbnails, status bar) with 32 full layers, at 640×480 and at 1024×1024.
##
## Measures, with vsync off so frame times are the real cost:
## - memory: the layers' pixels, the process's static memory and texture memory;
## - frame times while idle and while every layer cycles 8 ranges;
## - stroke latency: frame times while a pencil stroke moves on every frame
##   (sizes 1 and 32), the time a whole-layer fill takes to show, and the cost of
##   ending a stroke, undo and redo;
## - the undo memory those steps hold.
## Prints a table and fails when a stroke frame (95th percentile) is slower than
## STROKE_FRAME_LIMIT_MS or the layers take more memory than they should.
## Needs a real screen, so it is not part of run_tests.sh: see run_gpu_checks.sh.
##   "$GODOT_BIN" --path . --script res://tools/check_performance.gd

## A stroke frame slower than this (95th percentile) fails: 30 frames a second.
const STROKE_FRAME_LIMIT_MS: float = 33.3
const SIZES: Array[Vector2i] = [Vector2i(640, 480), Vector2i(1024, 1024)]
const LAYERS: int = 32
const STROKE_FRAMES: int = 120
const IDLE_FRAMES: int = 60
## Bytes per pixel of a layer: index and coverage (RG8).
const PIXEL_BYTES: int = 2
const TILE: int = 64

var _screen: MainScreen
var _failures: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	AppSettings.folder = OS.get_cache_dir().path_join("pixelforge_performance")
	DirAccess.make_dir_recursive_absolute(AppSettings.folder)
	_screen = MainScreen.new()
	root.add_child(_screen)
	await _frames(10)
	print("PixelForge performance check: %s, %s" % [OS.get_name(), RenderingServer.get_video_adapter_name()])
	for size: Vector2i in SIZES:
		await _measure(size)
	_screen.queue_free()
	await _frames(2)
	if _failures.is_empty():
		print("\nPASSED")
		quit(0)
	else:
		print("\nFAILED:\n  " + "\n  ".join(_failures))
		quit(1)


func _measure(size: Vector2i) -> void:
	print("\n== %d×%d, %d layers" % [size.x, size.y, LAYERS])
	# From a tiny document, so the one before is not counted.
	_screen.session.set_document(Document.create(Vector2i(8, 8)))
	await _frames(5)
	var static_before: float = Performance.get_monitor(Performance.MEMORY_STATIC)
	var started: int = Time.get_ticks_usec()
	var document: Document = _document(size)
	_screen.session.set_document(document)
	await _frames(3)
	_row("Open (make + show)", "%.0f ms" % _ms_since(started))
	await _frames(20)
	var layer_bytes: int = size.x * size.y * PIXEL_BYTES * LAYERS
	_row("Layer pixels", _mb(layer_bytes))
	_row("Static memory added", _mb(int(Performance.get_monitor(Performance.MEMORY_STATIC) - static_before)))
	_row("Texture memory (all)", _mb(int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))))
	var held: int = 0
	for layer: Layer in document.get_layers():
		held += layer.get_image().get_data_size()
	if held != layer_bytes:
		_failures.append("%d×%d: the layers hold %s, not %s" % [size.x, size.y, _mb(held), _mb(layer_bytes)])

	_screen.clock.pause()
	_row("Idle frame", _summary(await _frame_times(IDLE_FRAMES)))
	_screen.clock.play()
	_row("Cycling frame (8 ranges × 32)", _summary(await _frame_times(IDLE_FRAMES)))
	_screen.clock.pause()

	var session: EditorSession = _screen.session
	session.set_active_layer(document.get_layer(LAYERS - 1))
	session.tools.select(&"pencil")
	for brush_size: int in [1, 32]:
		session.brush.size = brush_size
		var ended: PackedFloat64Array = PackedFloat64Array()
		var times: PackedFloat64Array = await _stroke(size, ended)
		_row("Pencil %d px: stroke frame" % brush_size, _summary(times))
		_row("  end of stroke (undo step)", "%.1f ms" % ended[0])
		if _percentile(times, 0.95) > STROKE_FRAME_LIMIT_MS:
			_failures.append("%d×%d: pencil %d px stroke frames %s" % [size.x, size.y, brush_size, _summary(times)])
	var at: int = Time.get_ticks_usec()
	session.undo_stack.undo()
	await RenderingServer.frame_post_draw
	_row("Undo (to shown)", "%.1f ms" % _ms_since(at))
	at = Time.get_ticks_usec()
	session.undo_stack.redo()
	await RenderingServer.frame_post_draw
	_row("Redo (to shown)", "%.1f ms" % _ms_since(at))

	# A clear layer, so the fill covers all of it.
	var cleared: Layer = document.get_layer(0)
	cleared.set_image(Image.create_empty(size.x, size.y, false, Image.FORMAT_RG8))
	session.set_active_layer(cleared)
	session.undo_stack.clear()
	session.tools.select(&"fill")
	at = Time.get_ticks_usec()
	session.press(Vector2i(0, 0), Tool.Ink.SECONDARY)
	session.release(Vector2i(0, 0), Tool.Ink.SECONDARY)
	var filled: float = _ms_since(at)
	await RenderingServer.frame_post_draw
	_row("Fill whole layer (fill / to shown)", "%.1f / %.1f ms" % [filled, _ms_since(at)])
	_row("Undo memory of that fill", _mb(session.undo_stack.weight()))
	if cleared.get_coverage(size.x - 1, size.y - 1) == 0:
		_failures.append("%d×%d: the fill did not cover the layer" % [size.x, size.y])
	_row("Static memory now", _mb(int(Performance.get_monitor(Performance.MEMORY_STATIC))))


## Every layer covered (index and coverage vary), each cycling 8 ranges.
func _document(size: Vector2i) -> Document:
	var document: Document = Document.create(size)
	while document.layer_count() < LAYERS:
		document.add_layer(document.new_layer("Layer %d" % document.layer_count()))
	for at: int in LAYERS:
		# A 64×64 tile repeated: making every pixel in GDScript takes minutes.
		var data: PackedByteArray = PackedByteArray()
		data.resize(TILE * TILE * PIXEL_BYTES)
		for y: int in TILE:
			for x: int in TILE:
				var offset: int = (y * TILE + x) * PIXEL_BYTES
				data[offset] = (x + y * 3 + at * 7) & 0xFF
				# A quarter of each layer is clear, so every layer shows through.
				data[offset + 1] = 0 if ((x >> 4) + (y >> 4) + at) % 4 == 0 else 255
		var tile: Image = Image.create_from_data(TILE, TILE, false, Image.FORMAT_RG8, data)
		var picture: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RG8)
		for y: int in range(0, size.y, TILE):
			for x: int in range(0, size.x, TILE):
				picture.blit_rect(tile, Rect2i(Vector2i.ZERO, Vector2i(TILE, TILE)), Vector2i(x, y))
		var layer: Layer = document.get_layer(at)
		layer.set_image(picture)
		for range_at: int in CycleRangeSet.MAX_RANGES:
			layer.cycle_ranges.add(CycleRange.create(range_at * 32, range_at * 32 + 15, 5.0 + range_at))
	return document


## A stroke that moves on every frame, as a quick hand does; the frame times.
## `ended` gets the time the end of the stroke took.
func _stroke(size: Vector2i, ended: PackedFloat64Array) -> PackedFloat64Array:
	var session: EditorSession = _screen.session
	var times: PackedFloat64Array = PackedFloat64Array()
	var center: Vector2 = Vector2(size) / 2.0
	var radius: float = minf(size.x, size.y) * 0.4
	session.press(Vector2i(center + Vector2(radius, 0.0)), Tool.Ink.PRIMARY)
	await RenderingServer.frame_post_draw
	var last: int = Time.get_ticks_usec()
	for frame: int in STROKE_FRAMES:
		var angle: float = TAU * 3.0 * frame / STROKE_FRAMES
		var wobble: float = radius * (0.6 + 0.4 * sin(frame * 0.7))
		session.drag(Vector2i(center + Vector2(cos(angle), sin(angle)) * wobble))
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	var at: int = Time.get_ticks_usec()
	session.release(Vector2i(center + Vector2(radius, 0.0)), Tool.Ink.PRIMARY)
	ended.append(_ms_since(at))
	await _frames(2)
	return times


func _frame_times(count: int) -> PackedFloat64Array:
	var times: PackedFloat64Array = PackedFloat64Array()
	await RenderingServer.frame_post_draw
	var last: int = Time.get_ticks_usec()
	for frame: int in count:
		await RenderingServer.frame_post_draw
		var now: int = Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	return times


func _frames(count: int) -> void:
	for frame: int in count:
		await process_frame


static func _percentile(times: PackedFloat64Array, fraction: float) -> float:
	var sorted: PackedFloat64Array = times.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(fraction * sorted.size()) - 1, 0, sorted.size() - 1)]


static func _summary(times: PackedFloat64Array) -> String:
	var worst: float = 0.0
	for time: float in times:
		worst = maxf(worst, time)
	return "median %.1f ms, 95%% %.1f ms, worst %.1f ms" % [_percentile(times, 0.5), _percentile(times, 0.95), worst]


static func _ms_since(started: int) -> float:
	return (Time.get_ticks_usec() - started) / 1000.0


static func _mb(bytes: int) -> String:
	return "%.1f MB" % (bytes / 1048576.0)


static func _row(what: String, value: String) -> void:
	print("  %-36s %s" % [what, value])
