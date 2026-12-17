extends SceneTree
## M7-14: PixelForge's C64 exports shown by an emulated C64 (VICE), compared
## pixel for pixel with what PixelForge shows. See docs/EMULATOR_CHECKS.md.
##
## For each case it makes a document (a scene converted to the mode, or a drawn
## pattern using every colour in every place), exports it with the format
## PixelForge offers, wraps the file in a viewer program (tools/c64_viewer.gd),
## runs VICE's x64sc on it (warp, a cycle limit, a screenshot when it stops) and
## compares the screenshot's display window with the picture as exported: each
## screenshot pixel is taken as the nearest of the 16 C64 colours. It also checks
## the border colour and reports any colour VICE draws differently from
## PixelForge's palette.
##
##   VICE_BIN=/path/to/x64sc "$GODOT_BIN" --headless --path . --script res://tools/check_c64_vice.gd
##
## Optional: CHECK_OUT=/folder (default user://c64_vice_check) keeps the files,
## programs, screenshots and, for a case that fails, a picture of the
## differences (red). Exits 0 when every case matches, 1 when one does not, 2
## when VICE cannot be run.

## Emulated cycles before VICE stops: start-up, loading and a few frames.
const CYCLES: int = 6000000
## Where the display window's top left corner is in VICE's screenshot (normal
## borders, PAL: 384×272); searched around in case a VICE version differs.
const WINDOW: Vector2i = Vector2i(32, 35)
const SEARCH: int = 6
const BLUE: int = 6

var _vice: String = ""
var _out: String = ""
var _screens: ScreenCompare = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_vice = OS.get_environment("VICE_BIN")
	if _vice.is_empty() or not FileAccess.file_exists(_vice):
		printerr("Set VICE_BIN to VICE's x64sc (for example .../vice/bin/x64sc).")
		quit(2)
		return
	var out: String = OS.get_environment("CHECK_OUT")
	_out = ProjectSettings.globalize_path(out if not out.is_empty() else "user://c64_vice_check")
	DirAccess.make_dir_recursive_absolute(_out)
	AppSettings.folder = _out.path_join("settings")
	DirAccess.make_dir_recursive_absolute(AppSettings.folder)
	_screens = ScreenCompare.new(BuiltinPalettes.make(&"c64_pepto").get_colors(), WINDOW)
	_screens.search = SEARCH
	print("VICE: ", _vice)
	print("Files: ", _out)
	var failed: int = 0
	for case: String in ["koala_scene", "koala_pattern", "art_studio_scene", "art_studio_pattern",
			"sprites_multicolour", "sprites_hires"]:
		var result: String = _check(case)
		if result.begins_with("FAILED") or result.begins_with("ERROR"):
			failed += 1
		print("%-22s %s" % [case, result])
	for line: String in _screens.palette_report("VICE's pepto-pal", "C64 (Pepto)"):
		print(line)
	print("All cases match." if failed == 0 else "%d cases do not match." % failed)
	quit(1 if failed > 0 else 0)


## Makes, exports, runs and compares one case; a line for the report.
func _check(case: String) -> String:
	var session: EditorSession = _document_for(case)
	if session == null:
		return "ERROR: could not make the document"
	var extension: String = "koa" if case.begins_with("koala") else "art" if case.begins_with("art") else "spd"
	var file_path: String = _out.path_join(case + "." + extension)
	var problem: String = session.export_target(file_path)
	if not problem.is_empty():
		return "ERROR: export: " + problem
	var file: PackedByteArray = FileAccess.get_file_as_bytes(file_path)
	var program: PackedByteArray = C64Viewer.koala(file) if extension == "koa" \
		else C64Viewer.art_studio(file) if extension == "art" else C64Viewer.sprites(file)
	var program_path: String = _out.path_join(case + ".prg")
	var writing: FileAccess = FileAccess.open(program_path, FileAccess.WRITE)
	writing.store_buffer(program)
	writing.close()
	var shot_path: String = _out.path_join(case + "_vice.png")
	DirAccess.remove_absolute(shot_path)
	var output: Array = []
	OS.execute(_vice, PackedStringArray(["-config", _out.path_join("vicerc"), "-default", "-minimized", "-warp",
		"+sound", "-VICIIfilter", "0", "-VICIIextpal", "-VICIIpalette", "pepto-pal.vpl", "-autostartprgmode", "1",
		"-limitcycles", str(CYCLES), "-exitscreenshot", shot_path, "-autostart", program_path]), output, true)
	if not FileAccess.file_exists(shot_path):
		return "ERROR: VICE left no screenshot (see its output above)"
	var shot: Image = Image.load_from_file(shot_path)
	var expected: PackedInt32Array = PackedInt32Array()
	var size: Vector2i = _expected(session, expected)
	return _screens.compare(shot, expected, size, session.document.background_index,
		_out.path_join(case + "_diff.png"))


func _document_for(case: String) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	match case:
		"koala_scene":
			_scene(session, Vector2i(320, 200))
			_fail_on(session.convert_to_target(C64Profile.ID, &"multicolor", &"screen", TargetConvert.Fit.STRETCH,
				true, ColorMapper.Dithering.ORDERED))
		"art_studio_scene":
			_scene(session, Vector2i(320, 200))
			_fail_on(session.convert_to_target(C64Profile.ID, &"hires", &"screen", TargetConvert.Fit.STRETCH,
				true, ColorMapper.Dithering.ORDERED))
		"koala_pattern":
			_fail_on(session.new_target_document(C64Profile.ID, &"multicolor", &"screen"))
			session.document.background_index = BLUE
			_pattern(session, C64Profile.MULTICOLOR_CELL, 3)
		"art_studio_pattern":
			_fail_on(session.new_target_document(C64Profile.ID, &"hires", &"screen"))
			_pattern(session, C64Profile.CELL, 2)
		"sprites_multicolour":
			_fail_on(session.new_target_document(C64Profile.ID, C64Profile.SPRITE_MULTICOLOR, &"sprites_8"))
			session.document.background_index = BLUE
			_sprite_pattern(session, true)
		"sprites_hires":
			_fail_on(session.new_target_document(C64Profile.ID, C64Profile.SPRITE_HIRES, &"sprites_8"))
			session.document.background_index = 11
			_sprite_pattern(session, false)
	var choice: TargetProfiles.Choice = session.target_choice()
	if choice == null or not TargetCheck.clashes(session.document, choice.mode).is_empty():
		return null
	return session


func _fail_on(problem: String) -> void:
	if not problem.is_empty():
		printerr(problem)


## A sunset in the VGA palette: sky, sun and ground, many colours.
func _scene(session: EditorSession, size: Vector2i) -> void:
	session.new_document(size, null, BuiltinPalettes.make(&"vga_mode13h"))
	var layer: Layer = session.get_active_layer()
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


## Each cell its own `count` colours (every colour in every place somewhere),
## pixels cycling through them and the background.
func _pattern(session: EditorSession, cell: Vector2i, count: int) -> void:
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var image: Image = layer.get_image()
	var background: int = session.document.background_index
	var free: bool = count == 3
	for y: int in size.y:
		for x: int in size.x:
			var number: int = floori(float(y) / cell.y) * floori(float(size.x) / cell.x) + floori(float(x) / cell.x)
			var colours: PackedInt32Array = PackedInt32Array([number % 16, (number + 5) % 16, (number + 11) % 16])
			var choice: int = (x + y + number) % (count + (1 if free else 0))
			var index: int = background if free and choice == count else colours[choice]
			image.set_pixel(x, y, IndexImage.encode(index, IndexImage.OPAQUE))
	layer.set_image(image)


## 8 sprites: each its own colour; multicolour ones also white and yellow
## shared; every bit pair in every row.
func _sprite_pattern(session: EditorSession, multicolor: bool) -> void:
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var sprite_width: int = 12 if multicolor else 24
	var image: Image = layer.get_image()
	for y: int in size.y:
		for x: int in size.x:
			var sprite: int = floori(float(x) / sprite_width)
			var own: int = PackedInt32Array([2, 3, 4, 5, 8, 9, 10, 12])[sprite]
			var choice: int = (x + y * 3 + sprite) % (4 if multicolor else 2)
			var index: int = -1
			if multicolor:
				index = PackedInt32Array([-1, 1, own, 7])[choice]
			elif choice == 1 or (y + sprite) % 5 == 0:
				index = own
			if index >= 0:
				image.set_pixel(x, y, IndexImage.encode(index, IndexImage.OPAQUE))
	layer.set_image(image)


## The picture as the C64 should show it, one entry per screen pixel (double-wide
## pixels doubled), row by row; returns its size.
func _expected(session: EditorSession, into: PackedInt32Array) -> Vector2i:
	var choice: TargetProfiles.Choice = session.target_choice()
	var shown: AttributePicture = AttributePicture.of(session.document, choice.mode)
	var wide: int = 2 if choice.mode.id == &"multicolor" or choice.mode.id == C64Profile.SPRITE_MULTICOLOR else 1
	var size: Vector2i = Vector2i(shown.size.x * wide, shown.size.y)
	var sprites: bool = choice.mode.id == C64Profile.SPRITE_HIRES or choice.mode.id == C64Profile.SPRITE_MULTICOLOR
	if sprites:
		# The row of sprites, and 8 rows of background under it.
		size.y += 8
	into.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			into[y * size.x + x] = shown.index_at(floori(float(x) / wide), y) if y < shown.size.y else shown.background
	return size
