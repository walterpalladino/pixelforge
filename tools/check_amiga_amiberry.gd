extends SceneTree
## M7-21: PixelForge's Amiga ILBM exports shown by an emulated Amiga (Amiberry)
## through the Amiga's own ILBM reader, compared pixel for pixel with what
## PixelForge shows. See docs/EMULATOR_CHECKS.md.
##
## The Amiga boots Workbench 3.1 from a folder (unpacked from the Workbench disk)
## whose startup-sequence opens the case with MultiView on a screen of the file's
## own display mode (ilbm.datatype reads BMHD, CMAP, CAMG and BODY). Nothing of
## PixelForge runs in the emulator. The mouse pointer is made invisible (pointer
## preferences loaded by IPrefs), so nothing covers the picture.
##
## Each mode runs on a machine that has it: the OCS modes (LowRes, HiRes,
## Interlaced, Extra Half-Brite, HAM) on an A500 with the original chip set, the
## ECS modes (Super-HiRes) on an A500+. Amiberry has no screenshot command, so the
## check captures its window (macOS `screencapture`, which needs the Screen
## Recording permission) and finds the picture in it; each Amiga pixel is
## sampled at its centre and compared with the export's colour.
##
##   AMIBERRY_BIN=.../Amiberry.app/Contents/MacOS/Amiberry \
##   AMIGA_KICKSTART=.../kick31.rom AMIGA_WORKBENCH=.../amiga-os-310-workbench.adf \
##   AMIGA_STORAGE=.../amiga-os-310-storage.adf \
##   "$GODOT_BIN" --headless --path . --script res://tools/check_amiga_amiberry.gd
##
## AMIGA_KICKSTART is Kickstart 3.1 (40.63, A500/A600/A2000); AMIGA_WORKBENCH and
## AMIGA_STORAGE are the Workbench 3.1 Workbench and Storage disks (the Storage
## disk gives the NTSC and PAL monitor drivers). Needs python3 (to unpack the
## disks) and swiftc (Xcode's command line tools, for the window finder).
## Optional: CHECK_OUT=/folder (default user://amiga_amiberry_check), AMIGA_CASES
## (comma-separated case names, to run some). Exits 0 when every case matches, 1
## when one does not, 2 when something needed is missing.

## Seconds after starting Amiberry at which the window is captured, until a
## capture matches; the last one is reported.
const ATTEMPTS: PackedInt32Array = [14, 20, 26, 34, 44]
## Amiberry's display height in its window (points), set for every case: the
## window's title bar is what the window has above it.
const DISPLAY_HEIGHT: int = 568
## The colour space the capture is converted to (it comes in the display's).
## Capture pixels kept clear of the window's edges and rounded corners.
const CORNER: int = 24
const SRGB_PROFILE: String = "/System/Library/ColorSync/Profiles/sRGB Profile.icc"
## Largest difference per channel (0-255) still taken as the same colour.
const TOLERANCE: int = 24
const STARTUP: PackedStringArray = [
	"C:SetPatch QUIET",
	"C:MakeDir RAM:T RAM:Clipboards RAM:ENV RAM:ENV/Sys",
	"C:Copy >NIL: ENVARC: RAM:ENV ALL NOREQ",
	"Assign >NIL: ENV: RAM:ENV",
	"Assign >NIL: T: RAM:T",
	"Assign >NIL: CLIPS: RAM:Clipboards",
	"Assign >NIL: REXX: S:",
	"Assign >NIL: PRINTERS: DEVS:Printers",
	"Assign >NIL: KEYMAPS: DEVS:Keymaps",
	"Assign >NIL: LOCALE: SYS:Locale",
	"Assign >NIL: LIBS: SYS:Classes ADD",
	"Assign >NIL: HELP: SYS:Locale DEFER",
	"Assign >NIL: FONTS: SYS:Fonts",
	"DEVS:Monitors/PAL",
	"DEVS:Monitors/NTSC",
	"C:AddDataTypes REFRESH QUIET",
	"C:IPrefs",
	"SYS:Utilities/MultiView SYS:case.iff SCREEN BACKDROP",
]


class Case:
	extends RefCounted
	var name: String
	var profile_id: StringName
	var mode_id: StringName
	var screen_id: StringName
	var pattern: bool

	func _init(case_name: String, profile: StringName, mode: StringName, screen: StringName, is_pattern: bool) -> void:
		name = case_name
		profile_id = profile
		mode_id = mode
		screen_id = screen
		pattern = is_pattern

	func ecs() -> bool:
		return profile_id == AmigaEcsProfile.ID


## Where the picture was found in a capture, and how it compared.
class Found:
	extends RefCounted
	var origin: Vector2i = Vector2i.ZERO
	var scale: Vector2i = Vector2i.ONE
	var wrong: int = -1
	var first_wrong: String = ""
	var border: String = ""


var _amiberry: String = ""
var _kickstart: String = ""
var _out: String = ""
var _boot: String = ""
var _window_tool: String = ""
## Colours seen (as 0xRRGGBB) for colours expected, for the report.
var _colour_errors: Dictionary[int, int] = {}


func _initialize() -> void:
	_run.call_deferred()


func _cases() -> Array[Case]:
	var ocs: StringName = AmigaProfile.ID
	var ecs: StringName = AmigaEcsProfile.ID
	var all: Array[Case] = [
		Case.new("lowres_scene", ocs, &"lowres", &"pal", false),
		Case.new("lowres_laced_pattern", ocs, &"lowres_laced", &"ntsc", true),
		Case.new("hires_pattern", ocs, &"hires", &"pal", true),
		Case.new("hires_laced_scene", ocs, &"hires_laced", &"ntsc", false),
		Case.new("ehb_pattern", ocs, &"ehb", &"pal", true),
		Case.new("ehb_laced_scene", ocs, &"ehb_laced", &"ntsc", false),
		Case.new("ham_scene", ocs, &"ham", &"pal", false),
		Case.new("ham_laced_pattern", ocs, &"ham_laced", &"ntsc", true),
		Case.new("superhires_pattern", ecs, &"superhires", &"pal", true),
		Case.new("superhires_laced_scene", ecs, &"superhires_laced", &"ntsc", false),
	]
	var wanted: String = OS.get_environment("AMIGA_CASES")
	if wanted.is_empty():
		return all
	var chosen: Array[Case] = []
	for case: Case in all:
		if case.name in wanted.split(","):
			chosen.append(case)
	return chosen


func _run() -> void:
	_amiberry = OS.get_environment("AMIBERRY_BIN")
	_kickstart = OS.get_environment("AMIGA_KICKSTART")
	var workbench: String = OS.get_environment("AMIGA_WORKBENCH")
	var storage: String = OS.get_environment("AMIGA_STORAGE")
	for needed: String in [_amiberry, _kickstart, workbench, storage]:
		if needed.is_empty() or not FileAccess.file_exists(needed):
			printerr("Set AMIBERRY_BIN, AMIGA_KICKSTART (Kickstart 3.1), AMIGA_WORKBENCH and AMIGA_STORAGE " +
				"(Workbench 3.1 disks). Missing: '%s'" % needed)
			quit(2)
			return
	var out: String = OS.get_environment("CHECK_OUT")
	_out = ProjectSettings.globalize_path(out if not out.is_empty() else "user://amiga_amiberry_check")
	DirAccess.make_dir_recursive_absolute(_out)
	AppSettings.folder = _out.path_join("settings")
	DirAccess.make_dir_recursive_absolute(AppSettings.folder)
	var problem: String = _prepare(workbench, storage)
	if not problem.is_empty():
		printerr(problem)
		quit(2)
		return
	print("Amiberry: ", _amiberry)
	print("Files: ", _out)
	var failed: int = 0
	for case: Case in _cases():
		var result: String = _check(case)
		if not result.begins_with("ok"):
			failed += 1
		print("%-24s %s" % [case.name, result])
	if not _colour_errors.is_empty():
		print("Colours shown differently (expected -> seen):")
		for expected: int in _colour_errors:
			print("  #%06X -> #%06X" % [expected, _colour_errors[expected]])
	print("All cases match." if failed == 0 else "%d cases do not match." % failed)
	quit(1 if failed > 0 else 0)


# Setting up ------------------------------------------------------------------------------

## Unpacks Workbench into the boot folder (once), adds the monitors, the
## startup-sequence and the invisible pointer, and builds the window finder.
func _prepare(workbench: String, storage: String) -> String:
	_boot = _out.path_join("boot")
	if not FileAccess.file_exists(_boot.path_join("Utilities/MultiView")):
		var problem: String = _unpack(workbench, _boot)
		if not problem.is_empty():
			return problem
		var monitors: String = _out.path_join("storage")
		problem = _unpack(storage, monitors)
		if not problem.is_empty():
			return problem
		DirAccess.make_dir_recursive_absolute(_boot.path_join("Devs/Monitors"))
		for monitor: String in ["NTSC", "PAL"]:
			DirAccess.copy_absolute(monitors.path_join("Monitors").path_join(monitor),
				_boot.path_join("Devs/Monitors").path_join(monitor))
		for folder: String in ["Locale", "Fonts", "Prefs/Env-Archive/Sys"]:
			DirAccess.make_dir_recursive_absolute(_boot.path_join(folder))
	var startup: FileAccess = FileAccess.open(_boot.path_join("S/Startup-Sequence"), FileAccess.WRITE)
	startup.store_string("\n".join(STARTUP) + "\n")
	startup.close()
	var pointer: FileAccess = FileAccess.open(_boot.path_join("Prefs/Env-Archive/Sys/pointer.prefs"), FileAccess.WRITE)
	pointer.store_buffer(invisible_pointer())
	pointer.close()
	_window_tool = _out.path_join("amiga_window")
	if not FileAccess.file_exists(_window_tool):
		var output: Array = []
		var source: String = ProjectSettings.globalize_path("res://tools/amiga_window.swift")
		if OS.execute("swiftc", PackedStringArray(["-O", "-o", _window_tool, source]), output, true) != 0:
			return "swiftc could not build the window finder: %s" % str(output)
	return ""


func _unpack(adf: String, into: String) -> String:
	var output: Array = []
	var tool: String = ProjectSettings.globalize_path("res://tools/adf_extract.py")
	if OS.execute("python3", PackedStringArray(["-I", tool, adf, "--to", into]), output, true) != 0:
		return "Could not unpack %s: %s" % [adf, str(output)]
	return ""


## Pointer preferences (prefs/pointer.h: FORM PREF, PRHD, a PNTR chunk for the
## normal and the busy pointer) whose 16×1 image is clear: an invisible pointer.
static func invisible_pointer() -> PackedByteArray:
	var body: PackedByteArray = "PREF".to_ascii_buffer()
	body.append_array(_chunk("PRHD", _zeros(6)))
	for which: int in 2:
		var data: PackedByteArray = _zeros(16)  # pp_Reserved
		for value: int in [which, 0, 16, 1, 2, 1, 0, 0]:  # which, size, width, height, depth, ysize, x, y
			data.append_array(_word(value))
		data.append_array(_zeros(3 * 3))  # colours 1-3
		data.append_array(_zeros(2 * 2))  # two planes of one row: clear
		body.append_array(_chunk("PNTR", data))
	return _chunk("FORM", body)


static func _chunk(id: String, data: PackedByteArray) -> PackedByteArray:
	var bytes: PackedByteArray = id.to_ascii_buffer()
	bytes.append_array(_long(data.size()))
	bytes.append_array(data)
	if data.size() % 2 == 1:
		bytes.append(0)
	return bytes


static func _zeros(count: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count)
	return bytes


static func _word(value: int) -> PackedByteArray:
	return PackedByteArray([value >> 8 & 0xFF, value & 0xFF])


static func _long(value: int) -> PackedByteArray:
	return PackedByteArray([value >> 24 & 0xFF, value >> 16 & 0xFF, value >> 8 & 0xFF, value & 0xFF])


# One case ------------------------------------------------------------------------------

func _check(case: Case) -> String:
	var session: EditorSession = _document_for(case)
	if session == null:
		return "ERROR: could not make the document"
	var mode: TargetMode = session.target_choice().mode
	if not TargetCheck.clashes(session.document, mode).is_empty():
		return "ERROR: the document has clashes"
	var file_path: String = _out.path_join(case.name + ".iff")
	var problem: String = session.export_target(file_path)
	if not problem.is_empty():
		return "ERROR: export: " + problem
	DirAccess.copy_absolute(file_path, _boot.path_join("case.iff"))
	var shown: AttributePicture = AttributePicture.of(session.document, mode)
	if not OS.get_environment("AMIGA_DAMAGE").is_empty():
		print("%-24s damaged: entry 1's red changed, %d pixels use entry 1" % [case.name, _uses(shown, 1)])
		_damage(_boot.path_join("case.iff"))
	var expected: PackedColorArray = PackedColorArray()
	expected.resize(shown.size.x * shown.size.y)
	for y: int in shown.size.y:
		for x: int in shown.size.x:
			expected[y * shown.size.x + x] = shown.colors[shown.index_at(x, y)]
	return _show_and_compare(case, shown.size, expected, shown.colors[0])


## Starts Amiberry on the case's machine, captures its window at each attempt
## until the picture matches, and stops it.
func _show_and_compare(case: Case, size: Vector2i, expected: PackedColorArray, background: Color) -> String:
	# The model first: it is a preset (Kickstart included) that later options change.
	var args: PackedStringArray = PackedStringArray(["-G", "--model", "A500P" if case.ecs() else "A500",
		"-r", _kickstart, "-v", "3" if case.ecs() else "0",
		"-s", "uaehf0=dir,rw,DH0:Workbench:%s,0" % _boot,
		"-s", "filesystem2=rw,DH0:Workbench:%s,0" % _boot,
		"-s", "amiberry.scaling_method=0", "-s", "cpu_speed=max", "-s", "gfx_height_windowed=%d" % DISPLAY_HEIGHT])
	if String(case.mode_id).ends_with("_laced"):
		# Both fields woven ("double, frames"); otherwise one field is shown with
		# its lines doubled, and every other line of the picture is never seen.
		args.append_array(["-s", "gfx_linemode=double2"])
	if case.ecs():
		# Super-HiRes output, or Amiberry merges pairs of Super-HiRes pixels.
		args.append_array(["-s", "gfx_resolution=superhires", "-s", "gfx_width=1440", "-s", "gfx_height=568",
			"-s", "gfx_width_windowed=1440"])
	var process: int = OS.create_process(_amiberry, args)
	if process <= 0:
		return "ERROR: Amiberry did not start"
	var started: int = Time.get_ticks_msec()
	var found: Found = null
	var shot_path: String = _out.path_join(case.name + "_amiberry.png")
	for attempt: int in ATTEMPTS:
		var wait: int = attempt * 1000 - (Time.get_ticks_msec() - started)
		if wait > 0:
			OS.delay_msec(wait)
		if not OS.is_process_running(process):
			return "ERROR: Amiberry stopped"
		var shot: Image = _capture(process, shot_path)
		if shot == null:
			continue
		found = _compare(shot, size, expected, background, null)
		if found != null and found.wrong == 0:
			break
	OS.kill(process)
	if found == null:
		return "ERROR: no picture found in Amiberry's window (%s)" % shot_path
	if found.wrong == 0:
		return "ok: %d pixels match%s" % [size.x * size.y, found.border]
	var shot_again: Image = Image.load_from_file(shot_path)
	var diff: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	_compare(shot_again, size, expected, background, diff)
	diff.save_png(_out.path_join(case.name + "_diff.png"))
	return "FAILED: %d of %d pixels differ, first %s%s" % [found.wrong, size.x * size.y, found.first_wrong,
		found.border]


func _capture(process: int, path: String) -> Image:
	var output: Array = []
	if OS.execute(_window_tool, PackedStringArray([str(process)]), output) != 0 or output.is_empty():
		return null
	var window: PackedStringArray = str(output[0]).strip_edges().split(" ")
	DirAccess.remove_absolute(path)
	OS.execute("screencapture", PackedStringArray(["-x", "-o", "-l", window[0], path]))
	if not FileAccess.file_exists(path):
		return null
	# macOS tags the capture with the display's colour space (Display P3):
	# converted back to sRGB, the colours are the Amiga's again.
	OS.execute("sips", PackedStringArray(["--matchTo", SRGB_PROFILE, path]))
	var shot: Image = Image.load_from_file(path)
	if shot == null:
		return null
	shot.convert(Image.FORMAT_RGB8)
	# Below the title bar only (the window's height less Amiberry's display, in points).
	var points: int = window[4].to_int()
	var title: int = ceili(float(points - DISPLAY_HEIGHT) * shot.get_height() / points)
	shot = shot.get_region(Rect2i(0, title, shot.get_width(), shot.get_height() - title))
	shot.save_png(path)
	return shot


## Checking the check (AMIGA_DAMAGE=1): the file the Amiga reads gets colour
## entry 1's red changed in its CMAP, so a case must fail in the pixels that use
## entry 1 (in HAM, also those after them in their row that hold its colour).
func _damage(path: String) -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var at: int = bytes.find(0x43) # 'C'
	while at >= 0 and bytes.slice(at, at + 4).get_string_from_ascii() != "CMAP":
		at = bytes.find(0x43, at + 1)
	if at < 0:
		return
	bytes[at + 8 + 3] = bytes[at + 8 + 3] ^ 0xF0
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _uses(shown: AttributePicture, entry: int) -> int:
	var count: int = 0
	for y: int in shown.size.y:
		for x: int in shown.size.x:
			if shown.index_at(x, y) == entry:
				count += 1
	return count


# Finding and comparing the picture ------------------------------------------------------

## Finds the picture in the capture (the area that is not the border colour,
## below the title bar), then the scale (whole capture pixels per Amiga pixel)
## and the offset that match best, and compares every pixel. Draws `diff` when
## given (the expected colour where it matches, red where not).
func _compare(shot: Image, size: Vector2i, expected: PackedColorArray, background: Color, diff: Image) -> Found:
	var data: PackedByteArray = shot.get_data()
	var width: int = shot.get_width()
	var height: int = shot.get_height()
	var border: int = _rgb(data, width, CORNER, CORNER)
	var box: Rect2i = _content(data, width, height, border)
	if box.size.x < size.x or box.size.y < size.y:
		return null
	var scale: Vector2i = Vector2i(maxi(1, roundi(float(box.size.x) / size.x)), maxi(1, roundi(float(box.size.y) / size.y)))
	# The edges of the picture may be the border colour: search around the box.
	var best: Found = null
	for dy: int in range(-2 * scale.y, 2 * scale.y + 1):
		for dx: int in range(-2 * scale.x, 2 * scale.x + 1):
			var origin: Vector2i = box.position + Vector2i(dx, dy)
			var wrong: int = _sampled_wrong(data, width, height, origin, scale, size, expected)
			if best == null or wrong < best.wrong:
				best = Found.new()
				best.origin = origin
				best.scale = scale
				best.wrong = wrong
	best.wrong = 0
	for y: int in size.y:
		for x: int in size.x:
			var want: Color = expected[y * size.x + x]
			var seen: int = _at(data, width, height, best.origin, scale, Vector2i(x, y))
			var same: bool = seen >= 0 and _close(seen, _hex(want))
			if not same:
				if best.wrong == 0:
					best.first_wrong = "at (%d, %d): #%06X instead of #%06X" % [x, y, maxi(seen, 0), _hex(want)]
				best.wrong += 1
				if diff == null and seen >= 0:
					_colour_errors[_hex(want)] = seen
			if diff != null:
				diff.set_pixel(x, y, want if same else Color.RED)
	# The border is the picture's entry 0 on MultiView's screen.
	if not _close(border, _hex(background)) and diff == null:
		best.border = "; border #%06X" % border
	return best


## The rectangle of the capture that is not the border colour (clear of the
## window's rounded corners).
func _content(data: PackedByteArray, width: int, height: int, border: int) -> Rect2i:
	var left: int = width
	var right: int = -1
	var first: int = height
	var last: int = -1
	for y: int in range(CORNER, height - CORNER):
		var at_row: bool = false
		for x: int in range(CORNER, width - CORNER):
			if not _close(_rgb(data, width, x, y), border):
				left = mini(left, x)
				right = maxi(right, x)
				at_row = true
		if at_row:
			first = mini(first, y)
			last = maxi(last, y)
	if right < 0:
		return Rect2i()
	return Rect2i(left, first, right - left + 1, last - first + 1)


## Wrong pixels among a fixed sample of the picture.
func _sampled_wrong(data: PackedByteArray, width: int, height: int, origin: Vector2i, scale: Vector2i, size: Vector2i,
		expected: PackedColorArray) -> int:
	var wrong: int = 0
	for step: int in 600:
		var x: int = (step * 7919) % size.x
		var y: int = (step * 104729 + step / 3) % size.y
		var seen: int = _at(data, width, height, origin, scale, Vector2i(x, y))
		if seen < 0 or not _close(seen, _hex(expected[y * size.x + x])):
			wrong += 1
	return wrong


## The colour at the centre of Amiga pixel `pixel`, or -1 outside the capture.
func _at(data: PackedByteArray, width: int, height: int, origin: Vector2i, scale: Vector2i, pixel: Vector2i) -> int:
	var at: Vector2i = origin + pixel * scale + scale / 2
	if at.x < 0 or at.y < 0 or at.x >= width or at.y >= height:
		return -1
	return _rgb(data, width, at.x, at.y)


static func _rgb(data: PackedByteArray, width: int, x: int, y: int) -> int:
	var at: int = (y * width + x) * 3
	return data[at] << 16 | data[at + 1] << 8 | data[at + 2]


static func _hex(color: Color) -> int:
	return color.to_rgba32() >> 8


static func _close(a: int, b: int) -> bool:
	return absi((a >> 16 & 0xFF) - (b >> 16 & 0xFF)) <= TOLERANCE \
		and absi((a >> 8 & 0xFF) - (b >> 8 & 0xFF)) <= TOLERANCE \
		and absi((a & 0xFF) - (b & 0xFF)) <= TOLERANCE


# The documents ---------------------------------------------------------------------------

func _document_for(case: Case) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	if case.mode_id == &"ham" and not case.pattern:
		# HAM pictures are converted: conversion chooses the colours HAM reaches.
		var size: Vector2i = TargetProfiles.find(case.profile_id).get_mode(case.mode_id).get_screen(case.screen_id).size
		session.new_document(size, null, BuiltinPalettes.make(&"vga_mode13h"))
		_scene(session, session.document.get_palette().get_colors())
		if not session.convert_to_target(case.profile_id, case.mode_id, case.screen_id, TargetConvert.Fit.STRETCH,
				true).is_empty():
			return null
		return session
	if not session.new_target_document(case.profile_id, case.mode_id, case.screen_id).is_empty():
		return null
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	if case.pattern:
		_pattern(session, colors.size())
	else:
		_scene(session, colors)
	if TargetCheck.clashes(session.document, session.target_choice().mode).size() > 0:
		# HAM patterns are drawn freely and then mended.
		session.fix_clashes()
	return session


## A sky, a sun, ground and a grid of white squares, each pixel the nearest of
## `colors` (drawn in the mode's own palette: no conversion).
func _scene(session: EditorSession, colors: PackedColorArray) -> void:
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var image: Image = layer.get_image()
	for y: int in size.y:
		for x: int in size.x:
			var u: float = float(x) / size.x
			var v: float = float(y) / size.y
			var color: Color = Color.from_hsv(0.6 - v * 0.4, 0.7, 1.0 - v * 0.6)
			var distance: float = Vector2(u - 0.5, (v - 0.55) * size.y / size.x).length()
			if distance < 0.18:
				color = Color.from_hsv(0.08 + distance, 0.9, 1.0)
			if v > 0.75:
				color = Color.from_hsv(0.3, 0.6, 0.3 + float((x * 7 + y * 3) % 40) / 100.0)
			if (x * 40 / size.x + y * 32 / size.y) % 7 == 0:
				color = Color.WHITE
			image.set_pixel(x, y, IndexImage.encode(Oklab.nearest(color, colors), IndexImage.OPAQUE))
	layer.set_image(image)


## Every entry in every column and line (and so every plane bit in every place):
## single-pixel diagonals of all `count` entries, shifted every 8 pixels.
func _pattern(session: EditorSession, count: int) -> void:
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var image: Image = layer.get_image()
	for y: int in size.y:
		for x: int in size.x:
			var index: int = (x + y * 3 + x / 8 + (y / 8) * 5) % count
			image.set_pixel(x, y, IndexImage.encode(index, IndexImage.OPAQUE))
	layer.set_image(image)
