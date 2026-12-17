extends SceneTree
## M7-14: PixelForge's ZX Spectrum exports (.scr) shown by an emulated 48K
## (ZEsarUX), compared pixel for pixel with what PixelForge shows. See
## docs/EMULATOR_CHECKS.md.
##
## For each case it makes a document (a scene converted to the Spectrum, or a
## drawn pattern: every cell its own ink and paper, normal and BRIGHT, both
## blacks, some cells flashing), exports the .scr, and starts ZEsarUX with no
## window (`--vo null`), recording its video to a raw file and taking commands
## over its remote protocol (ZRCP). Once the 48K has started, the .scr is loaded
## into screen memory (16384), a few frames are drawn, and the emulator is told
## to exit. The last frame recorded is compared with the picture as exported,
## each pixel taken as the nearest Spectrum colour; a flashing cell may show
## either half of its flash.
##
##   ZESARUX_BIN=/path/to/zesarux "$GODOT_BIN" --headless --path . --script res://tools/check_zx_zesarux.gd
##
## On macOS ZESARUX_BIN is the binary in the app: .../zesarux.app/Contents/MacOS/zesarux.
## Optional: CHECK_OUT=/folder (default user://zx_zesarux_check). Exits 0 when
## every case matches, 1 when one does not, 2 when ZEsarUX cannot be run.

## ZEsarUX's picture with its border: 352×304, 3 bytes a pixel (blue, green, red).
const FRAME: Vector2i = Vector2i(352, 304)
const WINDOW: Vector2i = Vector2i(48, 56)
const PORT: int = 10123
## Milliseconds to wait for the 48K to start, and for frames after loading.
const START_WAIT: int = 3000
const DRAW_WAIT: int = 2500

var _zesarux: String = ""
var _out: String = ""
var _screens: ScreenCompare = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_zesarux = OS.get_environment("ZESARUX_BIN")
	if _zesarux.is_empty() or not FileAccess.file_exists(_zesarux):
		printerr("Set ZESARUX_BIN to ZEsarUX's binary (on macOS .../zesarux.app/Contents/MacOS/zesarux).")
		quit(2)
		return
	var out: String = OS.get_environment("CHECK_OUT")
	_out = ProjectSettings.globalize_path(out if not out.is_empty() else "user://zx_zesarux_check")
	DirAccess.make_dir_recursive_absolute(_out)
	AppSettings.folder = _out.path_join("settings")
	DirAccess.make_dir_recursive_absolute(AppSettings.folder)
	_screens = ScreenCompare.new(BuiltinPalettes.make(&"zx_spectrum").get_colors(), WINDOW)
	print("ZEsarUX: ", _zesarux)
	print("Files: ", _out)
	var failed: int = 0
	for case: String in ["scr_scene", "scr_pattern"]:
		var result: String = _check(case)
		if result.begins_with("FAILED") or result.begins_with("ERROR"):
			failed += 1
		print("%-22s %s" % [case, result])
	for line: String in _screens.palette_report("ZEsarUX", "ZX Spectrum"):
		print(line)
	print("All cases match." if failed == 0 else "%d cases do not match." % failed)
	quit(1 if failed > 0 else 0)


func _check(case: String) -> String:
	var session: EditorSession = _document_for(case)
	if session == null:
		return "ERROR: could not make the document"
	var file_path: String = _out.path_join(case + ".scr")
	var problem: String = session.export_target(file_path)
	if not problem.is_empty():
		return "ERROR: export: " + problem
	var raw_path: String = _out.path_join(case + ".raw")
	var trouble: String = _show(file_path, raw_path)
	if not trouble.is_empty():
		return "ERROR: " + trouble
	var video: PackedByteArray = FileAccess.get_file_as_bytes(raw_path)
	DirAccess.remove_absolute(raw_path)
	var frame_bytes: int = FRAME.x * FRAME.y * 3
	if video.size() < frame_bytes or video.size() % frame_bytes != 0:
		return "ERROR: the recorded video is %d bytes, not whole %d×%d frames" % [video.size(), FRAME.x, FRAME.y]
	# The raw video is blue, green, red.
	var last: PackedByteArray = video.slice(video.size() - frame_bytes)
	for at: int in range(0, last.size(), 3):
		var blue: int = last[at]
		last[at] = last[at + 2]
		last[at + 2] = blue
	var shot: Image = Image.create_from_data(FRAME.x, FRAME.y, false, Image.FORMAT_RGB8, last)
	shot.save_png(_out.path_join(case + "_zesarux.png"))
	var expected: PackedInt32Array = PackedInt32Array()
	var flashed: PackedInt32Array = PackedInt32Array()
	_expected(session, expected, flashed)
	return _screens.compare(shot, expected, ZxSpectrumProfile.SCREEN_SIZE, -1, _out.path_join(case + "_diff.png"),
		flashed)


## Starts ZEsarUX, loads the .scr when the 48K is ready, lets it draw, and stops
## it. An empty string, or what went wrong.
func _show(file_path: String, raw_path: String) -> String:
	DirAccess.remove_absolute(raw_path)
	# Through a pipe, so its banner stays out of the report.
	var started: Dictionary = OS.execute_with_pipe(_zesarux, PackedStringArray(["--noconfigfile", "--machine", "48k",
		"--vo", "null", "--vofile", raw_path, "--vofilefps", "5",
		"--enable-remoteprotocol", "--remoteprotocol-port", str(PORT)]), false)
	var process: int = started.get("pid", -1)
	if process <= 0:
		return "ZEsarUX did not start"
	var link: StreamPeerTCP = _connect()
	if link == null:
		OS.kill(process)
		return "no answer on port %d (ZRCP)" % PORT
	OS.delay_msec(START_WAIT)
	_send(link, "load-binary \"%s\" 16384 6912" % file_path)
	OS.delay_msec(DRAW_WAIT)
	_send(link, "exit-emulator")
	for _wait: int in 100:
		if not OS.is_process_running(process):
			break
		OS.delay_msec(100)
	if OS.is_process_running(process):
		OS.kill(process)
	return ""


func _connect() -> StreamPeerTCP:
	for _try: int in 75:
		var link: StreamPeerTCP = StreamPeerTCP.new()
		if link.connect_to_host("127.0.0.1", PORT) == OK:
			for _poll: int in 20:
				link.poll()
				if link.get_status() == StreamPeerTCP.STATUS_CONNECTED:
					return link
				if link.get_status() == StreamPeerTCP.STATUS_ERROR:
					break
				OS.delay_msec(10)
		OS.delay_msec(200)
	return null


func _send(link: StreamPeerTCP, command: String) -> void:
	link.poll()
	link.put_data((command + "\n").to_utf8_buffer())
	link.poll()


func _document_for(case: String) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	if case == "scr_scene":
		session.new_document(Vector2i(320, 200), null, BuiltinPalettes.make(&"vga_mode13h"))
		_scene(session)
		_fail_on(session.convert_to_target(ZxSpectrumProfile.ID, &"screen", &"screen", TargetConvert.Fit.STRETCH,
			true, ColorMapper.Dithering.ORDERED))
	else:
		_fail_on(session.new_target_document(ZxSpectrumProfile.ID, &"screen", &"screen"))
		_pattern(session)
	var choice: TargetProfiles.Choice = session.target_choice()
	if choice == null or not TargetCheck.clashes(session.document, choice.mode).is_empty():
		return null
	return session


func _fail_on(problem: String) -> void:
	if not problem.is_empty():
		printerr(problem)


func _scene(session: EditorSession) -> void:
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	var image: Image = layer.get_image()
	for y: int in size.y:
		for x: int in size.x:
			var color: Color = Color.from_hsv(0.6 - y / 400.0, 0.7, 1.0 - y / 300.0)
			var distance: float = Vector2(x - size.x * 0.5, y - size.y * 0.55).length()
			if distance < 60:
				color = Color.from_hsv(0.08 + distance / 600.0, 0.9, 1.0)
			if y > size.y * 0.75:
				color = Color.from_hsv(0.3, 0.6, 0.3 + float((x * 7 + y * 3) % 40) / 100.0)
			image.set_pixel(x, y, IndexImage.encode(Oklab.nearest(color, colors), IndexImage.OPAQUE))
	layer.set_image(image)


## Every cell its own ink and paper (the bright half in every other band of
## cells, so both blacks appear), pixels a diagonal mix; every 7th cell flashes.
func _pattern(session: EditorSession) -> void:
	var layer: Layer = session.get_active_layer()
	var image: Image = layer.get_image()
	var columns: int = 32
	for y: int in 192:
		for x: int in 256:
			var number: int = floori(y / 8.0) * columns + floori(x / 8.0)
			var half: int = 8 if floori(number / 16.0) % 2 == 1 else 0
			var ink: int = number % 8
			var paper: int = (floori(number / 8.0) + 3) % 8
			if paper == ink:
				paper = (ink + 4) % 8
			var index: int = (ink if (x * 3 + y + number) % 3 == 0 else paper) + half
			image.set_pixel(x, y, IndexImage.encode(index, IndexImage.OPAQUE))
	layer.set_image(image)
	for number: int in range(0, 32 * 24, 7):
		var cell: Vector2i = Vector2i(number % columns, floori(number / float(columns))) * 8
		_fail_on(session.set_flash(Rect2i(cell, Vector2i.ONE), true))


## The picture as exported, and in `flashed` what each pixel of a flashing cell
## shows on the other half of the flash (ink and paper swapped; elsewhere the
## same).
func _expected(session: EditorSession, into: PackedInt32Array, flashed: PackedInt32Array) -> void:
	var mode: TargetMode = session.target_choice().mode
	var shown: AttributePicture = AttributePicture.of(session.document, mode)
	var view: CellPairView = mode.attribute_views[0] as CellPairView
	var size: Vector2i = shown.size
	into.resize(size.x * size.y)
	flashed.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var index: int = shown.index_at(x, y)
			into[y * size.x + x] = index
			flashed[y * size.x + x] = index
	if shown.cells == null:
		return
	for top: int in range(0, size.y, 8):
		for left: int in range(0, size.x, 8):
			var place: Rect2i = Rect2i(left, top, 8, 8)
			if shown.cells.flags_at(place.position) & TargetCells.FLAG_FLASH == 0:
				continue
			var pair: PackedInt32Array = view.pair_of(shown, place)
			for y: int in range(top, top + 8):
				for x: int in range(left, left + 8):
					var first: bool = view.is_first(shown.index_at(x, y), pair[CellPairView.FIRST], pair[CellPairView.SECOND])
					flashed[y * size.x + x] = pair[CellPairView.SECOND] if first else pair[CellPairView.FIRST]
