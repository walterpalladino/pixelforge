extends SceneTree
## M7-26: PixelForge's raw VGA screen dumps (VgaRawFormat, with their .pal)
## shown by an emulated PC (DOSBox) and compared pixel for pixel with what
## PixelForge shows. See docs/EMULATOR_CHECKS.md.
##
## DOSBox (machine=vgaonly, an emulated VGA card) runs VGAVIEW.COM, a small DOS
## program built here from tools/vga_view.s: it sets the case's mode (13h, the
## tweaked modes through the VGA's registers, or 12h), writes the .pal to the DAC
## and copies the dump into video memory plane by plane, as VgaRawFormat says a
## program does. Nothing of PixelForge runs in the emulator. DOSBox has no
## screenshot command a program can give, so the check captures its window
## (macOS `screencapture`, which needs the Screen Recording permission) and finds
## the picture under the title bar; each VGA pixel is sampled at its centre and
## compared with the export's colour.
##
## With DPA_PLAY (Deluxe Paint Animation's PLAY.EXE, installed: see the doc), the
## Deluxe Paint LBM cases too: 13h pictures exported as Deluxe Paint IIe's PBM and
## Deluxe Paint II's planar ILBM (M7-27), shown by Deluxe Paint's own player
## (`PLAY -dt 600 CASE.LBM`, at a fixed CPU speed). The cycling cases have one
## Forward range: two captures must each match the picture at some offset of the
## range exactly, and the offsets must show it moved in PixelForge's direction at
## about its speed. Without DPA_PLAY those cases are skipped.
##
## With DP2_DIR (Deluxe Paint II's installed folder) and DPA_DIR (Deluxe Paint
## Animation's), the editor cases too (M7-28): the editor itself loads the export,
## driven by MOUSEKEY.COM (built here from tools/mouse_key.s: a scripted INT 33h
## mouse and the keyboard) from a script written here (MouseScript). It hides its
## menus (F10) and parks the pointer in the corner (POINTER, not compared): the
## picture must match exactly with cycling off, then cycling (Tab) is checked as
## for PLAY, then the editor saves the picture as BACK.LBM, which PixelForge must
## open as the same mode, pixels, colours and range. Each editor's drive holds its
## program files (not its pictures) and CASE.LBM, so the load requester's first
## entry is the case. A PCX case (CASE.PCX, no cycling) is loaded and saved through
## Deluxe Paint Animation's PCX choice. DPA_PLAY defaults to DPA_DIR's PLAY.EXE.
##
##   DOSBOX_BIN=.../dosbox.app/Contents/MacOS/DOSBox [DP2_DIR=... DPA_DIR=...] \
##   "$GODOT_BIN" --headless --path . --script res://tools/check_vga_dosbox.gd
##
## Needs DOSBox 0.74 (other versions should do: the options are the classic
## ones), mingw-w64's i686 assembler and objcopy (Homebrew `mingw-w64`, for the
## viewer) and swiftc (Xcode's command line tools, for the window finder).
## Optional: CHECK_OUT=/folder (default user://vga_dosbox_check), VGA_CASES
## (comma-separated case names), VGA_DAMAGE=1 (changes entry 1's red in each
## .pal the PC reads: the pixels using entry 1 must then fail). Exits 0 when every
## case matches, 1 when one does not, 2 when something needed is missing.

## Seconds after starting DOSBox at which the window is captured, until a
## capture matches; the last one is reported.
const ATTEMPTS: PackedInt32Array = [4, 7, 11, 16]
## Capture pixels this close to the window's bottom corners (rounded by macOS)
## are not compared: the picture reaches the window's edges.
const CORNER: int = 32
## Largest difference per channel (0-255) still taken as the same colour.
const TOLERANCE: int = 24
## The window's title bar is between these heights (points).
const TITLE_MIN: int = 12
const TITLE_MAX: int = 64
## VGAVIEW's letter for each mode.
const LETTERS: Dictionary[StringName, String] = {
	VgaProfile.MODE_13H: "1", VgaProfile.MODE_X: "x", VgaProfile.TWEAKED_400: "4",
	VgaProfile.TWEAKED_360: "6", VgaProfile.MODE_12H: "2",
}
## _at() for a pixel under a rounded corner.
const HIDDEN: int = -2
## The emulated CPU speed for PLAY.
const PLAY_CYCLES: int = 10000
## The cycling cases' range in 256 colours: entries 32-63, Forward, steps a second
## (in 12h's 16, CYCLE_START_16-CYCLE_END_16 at CYCLE_SPEED_16: under half a turn
## in CYCLE_GAP, or the captures could not tell the way it moved).
const CYCLE_START: int = 32
const CYCLE_END: int = 63
const CYCLE_SPEED: float = 4.0
const CYCLE_START_16: int = 2
const CYCLE_END_16: int = 15
const CYCLE_SPEED_16: float = 2.0
## Seconds between the two captures of a cycling case.
const CYCLE_GAP: float = 2.0
## The emulated CPU speed for the editors: slower and they lag the script.
const EDITOR_CYCLES: int = 30000
## The pointer's place while the picture is compared (parked at pixel 1, 1).
const POINTER: Rect2i = Rect2i(0, 0, 12, 12)
## Files of an install not copied: pictures (the load requester must list CASE.LBM
## first) and MOUSEKEY's own.
const NOT_COPIED: PackedStringArray = ["lbm", "bbm", "pcx", "anm", "MSCRIPT.BIN", "MLOG.BIN", "MOUSEKEY.COM"]
## Keys (scan code << 8 | character) for MouseScript.
const KEY_ENTER: int = 0x1C0D
const KEY_TAB: int = 0x0F09
const KEY_F10: int = 0x4400
const ASSEMBLER: String = "i686-w64-mingw32-as"
const OBJCOPY: String = "i686-w64-mingw32-objcopy"


class Case:
	extends RefCounted
	var name: String
	var mode_id: StringName
	var pattern: bool
	## The export written: a raw dump (VGAVIEW shows it) or a Deluxe Paint LBM
	## (vga_pbm, vga_ilbm: Deluxe Paint Animation's PLAY shows it).
	var format: StringName = &"vga_raw"
	## Whether the picture has a cycle range the PC must turn (_cycle_of()).
	var cycling: bool = false
	## The Deluxe Paint editor that loads and saves it (dp2, dpa), or none (PLAY).
	var editor: StringName = &""

	func _init(case_name: String, mode: StringName, is_pattern: bool, file_format: StringName = &"vga_raw",
			has_cycling: bool = false, paint_editor: StringName = &"") -> void:
		name = case_name
		mode_id = mode
		pattern = is_pattern
		format = file_format
		cycling = has_cycling
		editor = paint_editor

	## Whether the export is a Deluxe Paint LBM (PBM or ILBM).
	func is_lbm() -> bool:
		return format == &"vga_pbm" or format == &"vga_ilbm"

	## The export's extension: raw, lbm or pcx.
	func extension() -> String:
		if format == &"vga_raw":
			return "raw"
		return "pcx" if format == &"vga_pcx" else "lbm"


## Where the picture was found in a capture, and how it compared.
class Found:
	extends RefCounted
	var origin: Vector2i = Vector2i.ZERO
	var scale: Vector2i = Vector2i.ONE
	var wrong: int = -1
	var first_wrong: String = ""
	## Pixels under the window's rounded corners, not compared.
	var hidden: int = 0


var _dosbox: String = ""
var _out: String = ""
var _drive: String = ""
var _window_tool: String = ""
## Deluxe Paint Animation's PLAY.EXE (DPA_PLAY), or empty.
var _play: String = ""
## Deluxe Paint II's and Deluxe Paint Animation's folders (DP2_DIR, DPA_DIR), or empty.
var _editors: Dictionary[StringName, String] = {}
## Pixels of the picture not compared (the editors' pointer), or empty.
var _skip: Rect2i = Rect2i()
## Colours seen (as 0xRRGGBB) for colours expected, for the report.
var _colour_errors: Dictionary[int, int] = {}


func _initialize() -> void:
	_run.call_deferred()


func _cases() -> Array[Case]:
	var all: Array[Case] = [
		Case.new("13h_bands", VgaProfile.MODE_13H, false),
		Case.new("13h_scene", VgaProfile.MODE_13H, false),
		Case.new("13h_pattern", VgaProfile.MODE_13H, true),
		Case.new("mode_x_scene", VgaProfile.MODE_X, false),
		Case.new("mode_x_pattern", VgaProfile.MODE_X, true),
		Case.new("tweaked_400_pattern", VgaProfile.TWEAKED_400, true),
		Case.new("tweaked_360_scene", VgaProfile.TWEAKED_360, false),
		Case.new("tweaked_360_pattern", VgaProfile.TWEAKED_360, true),
		Case.new("12h_scene", VgaProfile.MODE_12H, false),
		Case.new("12h_pattern", VgaProfile.MODE_12H, true),
		Case.new("13h_scene_pbm", VgaProfile.MODE_13H, false, &"vga_pbm"),
		Case.new("13h_pattern_pbm", VgaProfile.MODE_13H, true, &"vga_pbm"),
		Case.new("13h_cycle_pbm", VgaProfile.MODE_13H, true, &"vga_pbm", true),
		Case.new("13h_scene_ilbm", VgaProfile.MODE_13H, false, &"vga_ilbm"),
		Case.new("13h_pattern_ilbm", VgaProfile.MODE_13H, true, &"vga_ilbm"),
		Case.new("13h_cycle_ilbm", VgaProfile.MODE_13H, true, &"vga_ilbm", true),
		Case.new("dp2_13h_ilbm", VgaProfile.MODE_13H, true, &"vga_ilbm", true, &"dp2"),
		Case.new("dp2_12h_ilbm", VgaProfile.MODE_12H, true, &"vga_ilbm", true, &"dp2"),
		Case.new("dpa_13h_pbm", VgaProfile.MODE_13H, true, &"vga_pbm", true, &"dpa"),
		Case.new("dpa_13h_pcx", VgaProfile.MODE_13H, true, &"vga_pcx", false, &"dpa"),
	]
	var wanted: String = OS.get_environment("VGA_CASES")
	if wanted.is_empty():
		return all
	var chosen: Array[Case] = []
	for case: Case in all:
		if case.name in wanted.split(","):
			chosen.append(case)
	return chosen


func _run() -> void:
	_dosbox = OS.get_environment("DOSBOX_BIN")
	if _dosbox.is_empty() or not FileAccess.file_exists(_dosbox):
		printerr("Set DOSBOX_BIN to DOSBox's executable. Missing: '%s'" % _dosbox)
		quit(2)
		return
	var out: String = OS.get_environment("CHECK_OUT")
	_out = ProjectSettings.globalize_path(out if not out.is_empty() else "user://vga_dosbox_check")
	DirAccess.make_dir_recursive_absolute(_out)
	AppSettings.folder = _out.path_join("settings")
	DirAccess.make_dir_recursive_absolute(AppSettings.folder)
	var problem: String = _prepare()
	if not problem.is_empty():
		printerr(problem)
		quit(2)
		return
	print("DOSBox: ", _dosbox)
	print("Files: ", _out)
	print("PLAY: ", _play if not _play.is_empty() else "(DPA_PLAY not set: LBM cases skipped)")
	print("Deluxe Paint II: ", _editors.get(&"dp2", "(DP2_DIR not set: its cases skipped)"))
	print("Deluxe Paint Animation: ", _editors.get(&"dpa", "(DPA_DIR not set: its cases skipped)"))
	var failed: int = 0
	for case: Case in _cases():
		var result: String = _skipped(case)
		if result.is_empty():
			result = _check(case)
		if not result.begins_with("ok") and not result.begins_with("skipped"):
			failed += 1
		print("%-22s %s" % [case.name, result])
	if not _colour_errors.is_empty():
		print("Colours shown differently (expected -> seen):")
		for expected: int in _colour_errors:
			print("  #%06X -> #%06X" % [expected, _colour_errors[expected]])
	print("All cases match." if failed == 0 else "%d cases do not match." % failed)
	quit(1 if failed > 0 else 0)


## Why a case is not run (what it needs is not set), or empty.
func _skipped(case: Case) -> String:
	if case.editor == &"dp2" and not _editors.has(case.editor):
		return "skipped: set DP2_DIR to Deluxe Paint II's folder"
	if case.editor == &"dpa" and not _editors.has(case.editor):
		return "skipped: set DPA_DIR to Deluxe Paint Animation's folder"
	if case.is_lbm() and case.editor.is_empty() and _play.is_empty():
		return "skipped: set DPA_PLAY to Deluxe Paint Animation's PLAY.EXE"
	return ""


# Setting up ------------------------------------------------------------------------------

## The DOS drive (a folder), the viewer assembled into it, the window finder.
func _prepare() -> String:
	_drive = _out.path_join("drive")
	DirAccess.make_dir_recursive_absolute(_drive)
	var output: Array = []
	var problem: String = _assemble("vga_view", _drive.path_join("VGAVIEW.COM"))
	if not problem.is_empty():
		return problem
	for editor: StringName in [&"dp2", &"dpa"]:
		var folder: String = OS.get_environment("DP2_DIR" if editor == &"dp2" else "DPA_DIR")
		if folder.is_empty():
			continue
		if not FileAccess.file_exists(folder.path_join("DP.EXE" if editor == &"dp2" else "DA.EXE")):
			return "%s is not Deluxe Paint's folder: '%s'" % ["DP2_DIR" if editor == &"dp2" else "DPA_DIR", folder]
		_editors[editor] = folder
	if not _editors.is_empty():
		problem = _assemble("mouse_key", _out.path_join("MOUSEKEY.COM"))
		if not problem.is_empty():
			return problem
	_window_tool = _out.path_join("emulator_window")
	if not FileAccess.file_exists(_window_tool):
		var finder: String = ProjectSettings.globalize_path("res://tools/amiga_window.swift")
		if OS.execute("swiftc", PackedStringArray(["-O", "-o", _window_tool, finder]), output, true) != 0:
			return "swiftc could not build the window finder: %s" % str(output)
	var play: String = OS.get_environment("DPA_PLAY")
	if play.is_empty() and _editors.has(&"dpa"):
		play = _editors[&"dpa"].path_join("PLAY.EXE")
	if not play.is_empty():
		if not FileAccess.file_exists(play):
			return "DPA_PLAY names no file: '%s'" % play
		DirAccess.copy_absolute(play, _drive.path_join("PLAY.EXE"))
		_play = play
	return ""


## tools/<name>.s assembled into a .COM program at `com`.
func _assemble(name: String, com: String) -> String:
	var output: Array = []
	var source: String = ProjectSettings.globalize_path("res://tools/%s.s" % name)
	var object: String = _out.path_join(name + ".o")
	if OS.execute(ASSEMBLER, PackedStringArray(["-o", object, source]), output, true) != 0:
		return "%s could not assemble %s (Homebrew: brew install mingw-w64): %s" % [ASSEMBLER, name, str(output)]
	if OS.execute(OBJCOPY, PackedStringArray(["-O", "binary", "-j", ".text", object, com]), output, true) != 0:
		return "%s could not make %s: %s" % [OBJCOPY, com.get_file(), str(output)]
	return ""


## An editor case's drive: the editor's program files and _folders_of(), MOUSEKEY,
## no BACK.LBM or BACK.PCX left from an earlier run. Empty if it could not be made.
func _editor_drive(case: Case) -> String:
	var drive: String = _out.path_join(case.editor + "_drive")
	DirAccess.make_dir_recursive_absolute(drive)
	for extension: String in ["LBM", "PCX"]:
		DirAccess.remove_absolute(drive.path_join("BACK." + extension))
	var install: String = _editors[case.editor]
	for file: String in DirAccess.get_files_at(install):
		if file.get_extension().to_lower() in NOT_COPIED or file.to_upper() in NOT_COPIED:
			continue
		if DirAccess.copy_absolute(install.path_join(file), drive.path_join(file)) != OK:
			return ""
	for folder: String in _folders_of(case.editor):
		DirAccess.make_dir_recursive_absolute(drive.path_join(folder))
		for file: String in DirAccess.get_files_at(install.path_join(folder)):
			DirAccess.copy_absolute(install.path_join(folder).path_join(file), drive.path_join(folder).path_join(file))
	if DirAccess.copy_absolute(_out.path_join("MOUSEKEY.COM"), drive.path_join("MOUSEKEY.COM")) != OK:
		return ""
	return drive


## The folders of an editor's install it needs on its drive: Deluxe Paint
## Animation's fonts (it stops without them).
static func _folders_of(editor: StringName) -> PackedStringArray:
	return PackedStringArray(["MONOFONT", "CLRFONT"]) if editor == &"dpa" else PackedStringArray()


## DOSBox's settings for one case: a plain VGA card, the window at the mode's own
## size with no scaler or aspect correction, VGAVIEW (or PLAY) started at once.
## PLAY needs a fixed speed: at `cycles=max` it shows only black. `-dt` keeps a
## picture up (seconds); `-wait` would wait for a key before showing it.
func _config(case: Case, drive: String = "") -> String:
	if not case.editor.is_empty():
		return _editor_config(case, drive)
	var lines: PackedStringArray = [
		"[sdl]", "fullscreen=false", "output=opengl", "windowresolution=original", "autolock=false",
		"[render]", "aspect=false", "scaler=none", "frameskip=0",
		"[dosbox]", "machine=vgaonly",
		"[cpu]", "cycles=fixed %d" % PLAY_CYCLES if case.is_lbm() else "cycles=max",
		"[mixer]", "nosound=true",
		"[speaker]", "pcspeaker=false",
		"[autoexec]", "mount c \"%s\"" % _drive, "c:",
		"PLAY -dt 600 CASE.LBM" if case.is_lbm() else "VGAVIEW %s" % LETTERS[case.mode_id],
	]
	return _write_config(case, lines)


## An editor's settings: as _config()'s, at EDITOR_CYCLES, MOUSEKEY started first.
## Deluxe Paint II's `f` is its 320×200 256-colour mode, `k` its 640×480 16-colour.
func _editor_config(case: Case, drive: String) -> String:
	var command: String = "DA"
	if case.editor == &"dp2":
		command = "DP F" if case.mode_id == VgaProfile.MODE_13H else "DP K"
	var lines: PackedStringArray = [
		"[sdl]", "fullscreen=false", "output=opengl", "windowresolution=original", "autolock=false",
		"[render]", "aspect=false", "scaler=none", "frameskip=0",
		"[dosbox]", "machine=vgaonly",
		"[cpu]", "cycles=fixed %d" % EDITOR_CYCLES,
		"[mixer]", "nosound=true",
		"[speaker]", "pcspeaker=false",
		"[autoexec]", "mount c \"%s\"" % drive, "c:", "MOUSEKEY", command,
	]
	return _write_config(case, lines)


func _write_config(case: Case, lines: PackedStringArray) -> String:
	var path: String = _out.path_join(case.name + ".conf")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("\n".join(lines) + "\n")
	file.close()
	return path


# One case ------------------------------------------------------------------------------

func _check(case: Case) -> String:
	var session: EditorSession = _document_for(case)
	if session == null:
		return "ERROR: could not make the document"
	var mode: TargetMode = session.target_choice().mode
	if not TargetCheck.clashes(session.document, mode).is_empty():
		return "ERROR: the document has clashes"
	var cycle: CycleRange = _cycle_of(case)
	if case.cycling:
		session.document.cycle_ranges.add(cycle.clone())
		session.get_active_layer().use_document_ranges = true
	var file_path: String = _out.path_join("%s.%s" % [case.name, case.extension()])
	var problem: String = session.export_target(file_path, case.format)
	if not problem.is_empty():
		return "ERROR: export: " + problem
	if case.cycling and IffForm.parse(FileAccess.get_file_as_bytes(file_path)).find("CRNG") == null:
		return "ERROR: the export has no cycle range: %s" % "; ".join(session.export_warnings)
	var damaged: bool = not OS.get_environment("VGA_DAMAGE").is_empty()
	var shown: AttributePicture = AttributePicture.of(session.document, mode)
	if damaged:
		print("%-22s damaged: entry 1's red changed, %d pixels use entry 1" % [case.name, _uses(shown, 1)])
	var drive: String = _drive
	if not case.editor.is_empty():
		drive = _editor_drive(case)
		if drive.is_empty():
			return "ERROR: could not copy %s's files" % _editors[case.editor]
	if case.format != &"vga_raw":
		var copy: String = drive.path_join("CASE." + case.extension().to_upper())
		DirAccess.copy_absolute(file_path, copy)
		if damaged and case.is_lbm():
			_damage_lbm(copy)
		elif damaged:
			_damage_pcx(copy)
	else:
		DirAccess.copy_absolute(file_path, _drive.path_join("CASE.RAW"))
		DirAccess.copy_absolute(file_path.get_basename() + ".pal", _drive.path_join("CASE.PAL"))
		if damaged:
			_damage(_drive.path_join("CASE.PAL"), mode)
	var colors: PackedColorArray = VgaProfile.picture_of(shown, mode).colors
	if not case.editor.is_empty():
		return _in_editor(case, session, shown, colors, cycle, drive)
	if case.cycling:
		return _show_cycling(case, shown, colors, cycle)
	return _show_and_compare(case, shown.size, _expected(shown, colors, null, 0))


## Each pixel's colour as PixelForge shows it, with `cycle` (when given) at
## `offset`: a pixel of index i in the range shows the colour of entry start +
## (i − start + offset) mod len (CycleMath).
static func _expected(shown: AttributePicture, colors: PackedColorArray, cycle: CycleRange, offset: int) \
		-> PackedColorArray:
	var expected: PackedColorArray = PackedColorArray()
	expected.resize(shown.size.x * shown.size.y)
	for y: int in shown.size.y:
		for x: int in shown.size.x:
			var index: int = shown.index_at(x, y)
			if cycle != null and index >= cycle.start_index and index <= cycle.end_index:
				index = cycle.start_index + posmod(index - cycle.start_index + offset, cycle.length())
			expected[y * shown.size.x + x] = colors[index]
	return expected


## Starts DOSBox on the case, captures its window at each attempt until the
## picture matches, and stops it.
func _show_and_compare(case: Case, size: Vector2i, expected: PackedColorArray) -> String:
	var process: int = OS.create_process(_dosbox, PackedStringArray(["-conf", _config(case), "-noconsole"]))
	if process <= 0:
		return "ERROR: DOSBox did not start"
	var started: int = Time.get_ticks_msec()
	var found: Found = null
	var shot_path: String = _out.path_join(case.name + "_dosbox.png")
	for attempt: int in ATTEMPTS:
		var wait: int = attempt * 1000 - (Time.get_ticks_msec() - started)
		if wait > 0:
			OS.delay_msec(wait)
		if not OS.is_process_running(process):
			return "ERROR: DOSBox stopped (VGAVIEW could not read the files?)"
		var shot: Image = _capture(process, shot_path, size)
		if shot == null:
			continue
		found = _compare(shot, size, expected, null)
		if found != null and found.wrong == 0:
			break
	OS.kill(process)
	if found == null:
		return "ERROR: no picture found in DOSBox's window (%s)" % shot_path
	if case.name.ends_with("_bands"):
		var bands_shot: Image = Image.load_from_file(shot_path)
		bands_shot.convert(Image.FORMAT_RGB8)
		_report_bands(bands_shot, found, size)
	if found.wrong == 0:
		return "ok: %d pixels match, %d under the window's corners not compared (%d×%d capture pixels each)" % [
			size.x * size.y - found.hidden, found.hidden, found.scale.x, found.scale.y]
	var shot_again: Image = Image.load_from_file(shot_path)
	shot_again.convert(Image.FORMAT_RGB8)
	var diff: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	_compare(shot_again, size, expected, diff)
	diff.save_png(_out.path_join(case.name + "_diff.png"))
	return "FAILED: %d of %d pixels differ, first %s" % [found.wrong, size.x * size.y, found.first_wrong]


## One capture of a cycling case: the range's offset it shows best, how it
## compared at that offset, and when it was taken.
class Seen:
	extends RefCounted
	var offset: int = -1
	var found: Found = null
	var msec: int = 0


## A cycling case (PLAY turns the range): captures until one shows the picture
## exactly at some offset of the range, then again CYCLE_GAP seconds later. Both
## must match exactly, and the range must have moved in PixelForge's direction
## (Forward: colours up the range, offset −steps) by about CYCLE_SPEED × the time
## between them.
func _show_cycling(case: Case, shown: AttributePicture, colors: PackedColorArray, cycle: CycleRange) -> String:
	var frames: Array[PackedColorArray] = _frames(shown, colors, cycle)
	var process: int = OS.create_process(_dosbox, PackedStringArray(["-conf", _config(case), "-noconsole"]))
	if process <= 0:
		return "ERROR: DOSBox did not start"
	var started: int = Time.get_ticks_msec()
	var first: Seen = null
	for attempt: int in ATTEMPTS:
		var wait: int = attempt * 1000 - (Time.get_ticks_msec() - started)
		if wait > 0:
			OS.delay_msec(wait)
		first = _capture_offset(process, case.name + "_dosbox_1.png", shown.size, frames)
		if first != null and first.found.wrong == 0:
			break
	var second: Seen = null
	if first != null and first.found.wrong == 0:
		OS.delay_msec(maxi(0, first.msec + roundi(CYCLE_GAP * 1000.0) - Time.get_ticks_msec()))
		second = _capture_offset(process, case.name + "_dosbox_2.png", shown.size, frames)
	OS.kill(process)
	return _cycling_verdict(first, second, shown.size, cycle)


## The picture as PixelForge shows it at each offset of `cycle`.
static func _frames(shown: AttributePicture, colors: PackedColorArray, cycle: CycleRange) -> Array[PackedColorArray]:
	var frames: Array[PackedColorArray] = []
	for offset: int in cycle.length():
		frames.append(_expected(shown, colors, cycle, offset))
	return frames


## The range of a cycling case: CYCLE_START-CYCLE_END, or in 16 colours
## CYCLE_START_16-CYCLE_END_16 at CYCLE_SPEED_16, Forward.
static func _cycle_of(case: Case) -> CycleRange:
	if case.mode_id == VgaProfile.MODE_12H:
		return CycleRange.create(CYCLE_START_16, CYCLE_END_16, CYCLE_SPEED_16)
	return CycleRange.create(CYCLE_START, CYCLE_END, CYCLE_SPEED)


## Whether two captures of a cycling picture (CYCLE_GAP apart) each match it
## exactly at some offset, and the range moved PixelForge's way at its speed.
func _cycling_verdict(first: Seen, second: Seen, size: Vector2i, cycle: CycleRange) -> String:
	var pixels: int = size.x * size.y
	if first == null:
		return "ERROR: no picture found in DOSBox's window"
	if first.found.wrong != 0:
		return "FAILED: no offset of the range matches: %d of %d pixels differ at the best (%d), first %s" % [
			first.found.wrong, pixels, first.offset, first.found.first_wrong]
	if second == null:
		return "ERROR: no picture in the second capture"
	if second.found.wrong != 0:
		return "FAILED: second capture: %d pixels differ at the best offset (%d), first %s" % [
			second.found.wrong, second.offset, second.found.first_wrong]
	var seconds: float = (second.msec - first.msec) / 1000.0
	var steps: int = posmod(first.offset - second.offset, cycle.length())
	var wanted: float = cycle.speed * seconds
	var report: String = "offsets %d then %d, %.2f s apart: %d steps (%.1f expected at %.0f a second)" % [
		first.offset, second.offset, seconds, steps, wanted, cycle.speed]
	if steps == 0:
		return "FAILED: the range did not move: " + report
	if steps > cycle.length() / 2.0:
		return "FAILED: the range moved the other way (%d steps back): %s" % [cycle.length() - steps, report]
	if absf(steps - wanted) > maxf(2.0, wanted * 0.35):
		return "FAILED: the range moved at the wrong speed: " + report
	return "ok: both captures match exactly (%d pixels each); %s" % [pixels - first.found.hidden, report]


## Captures the window and finds the offset of the range it shows: the picture's
## place and the offset whose frame fit the most sampled
## pixels, then every pixel compared at it. Null without a picture.
func _capture_offset(process: int, file_name: String, size: Vector2i, frames: Array[PackedColorArray]) -> Seen:
	if not OS.is_process_running(process):
		return null
	var taken: int = Time.get_ticks_msec()
	var shot: Image = _capture(process, _out.path_join(file_name), size)
	if shot == null:
		return null
	var data: PackedByteArray = shot.get_data()
	var width: int = shot.get_width()
	var height: int = shot.get_height()
	if width < size.x or height < size.y:
		return null
	var scale: Vector2i = Vector2i(maxi(1, roundi(float(width) / size.x)), maxi(1, roundi(float(height) / size.y)))
	var seen: Seen = Seen.new()
	seen.msec = taken
	var fewest: int = -1
	for dy: int in range(-scale.y, scale.y + 1):
		for dx: int in range(-scale.x, scale.x + 1):
			for offset: int in frames.size():
				var wrong: int = _sampled_wrong(data, width, height, Vector2i(dx, dy), scale, size, frames[offset])
				if fewest < 0 or wrong < fewest:
					fewest = wrong
					seen.offset = offset
	seen.found = _compare(shot, size, frames[seen.offset], null)
	return seen


## The window's capture below its title bar; null when there is no
## window yet or its content does not have the picture's proportions.
func _capture(process: int, path: String, size: Vector2i) -> Image:
	var output: Array = []
	if OS.execute(_window_tool, PackedStringArray([str(process)]), output) != 0 or output.is_empty():
		return null
	var window: PackedStringArray = str(output[0]).strip_edges().split(" ")
	var points: Vector2i = Vector2i(window[3].to_int(), window[4].to_int())
	var title: int = _title_of(points, size)
	if title < 0:
		return null
	DirAccess.remove_absolute(path)
	OS.execute("screencapture", PackedStringArray(["-x", "-o", "-l", window[0], path]))
	if not FileAccess.file_exists(path):
		return null
	# DOSBox's OpenGL output is not colour-managed: the capture holds the DAC's
	# colours as they are (tagged Display P3, which is not converted: that would
	# move saturated colours; the "surface" output loses blue on recent macOS).
	var shot: Image = Image.load_from_file(path)
	if shot == null:
		return null
	shot.convert(Image.FORMAT_RGB8)
	var top: int = roundi(float(title) * shot.get_height() / points.y)
	shot = shot.get_region(Rect2i(0, top, shot.get_width(), shot.get_height() - top))
	shot.save_png(path)
	return shot


## The title bar's height (points) of a window `points` big showing a picture of
## `size`: DOSBox may draw it at its size, or with its width or height doubled
## (it doubles 320-wide modes' pixels, and lines of double-scanned ones), so the
## content's height is one of those, and the title bar the rest. -1 if none fits.
static func _title_of(points: Vector2i, size: Vector2i) -> int:
	for factor: float in [1.0, 2.0, 0.5, 4.0, 0.25]:
		var content: int = roundi(points.x * factor * size.y / size.x)
		var title: int = points.y - content
		if title >= TITLE_MIN and title <= TITLE_MAX:
			return title
	return -1


## Checking the check (VGA_DAMAGE=1): entry 1's red in the .pal the PC reads is
## changed by 32 of 63 levels, so the pixels using entry 1 must fail.
func _damage(path: String, mode: TargetMode) -> void:
	var dac: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var register: int = VgaProfile.ATTRIBUTE_DAC[1] if mode.id == VgaProfile.MODE_12H else 1
	dac[register * 3] = dac[register * 3] ^ 0x20
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(dac)
	file.close()


## The same for an LBM: entry 1's red in its CMAP (8-bit values, so 32 levels of
## 63 is 0x80).
func _damage_lbm(path: String) -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var cmap: int = ByteReader.latin1(bytes).find("CMAP")
	var red: int = cmap + 8 + 3
	bytes[red] = bytes[red] ^ 0x80
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## The same for a 256-colour PCX: entry 1's red in the 768-byte palette at its end.
func _damage_pcx(path: String) -> void:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var red: int = bytes.size() - 768 + 3
	bytes[red] = bytes[red] ^ 0x80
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


# The editors (M7-28) -----------------------------------------------------------------------

## A script for MOUSEKEY (tools/mouse_key.s, MSCRIPT.BIN): records of an op and
## two little-endian words, the times from MOUSEKEY's start (18.2 ticks a second).
class MouseScript:
	extends RefCounted
	const TICKS: float = 18.2065
	var bytes: PackedByteArray = PackedByteArray()
	var _ticks: int = 0

	## Waits until `seconds` after the start (no wait when already past).
	func at(seconds: float) -> MouseScript:
		var target: int = roundi(seconds * TICKS)
		_op(3, maxi(0, target - _ticks), 0)
		_ticks = maxi(_ticks, target)
		return self

	## The pointer to driver coordinates (8 a pixel in the editors' modes).
	func move(x: int, y: int) -> MouseScript:
		return _op(1, x, y)

	func buttons(mask: int) -> MouseScript:
		return _op(2, mask, 0)

	## A key: scan code << 8 | character, or a character alone.
	func key(word: int) -> MouseScript:
		return _op(4, word, 0)

	func text(characters: String) -> MouseScript:
		for place: int in characters.length():
			key(characters.unicode_at(place))
		return self

	func ended() -> PackedByteArray:
		_op(0, 0, 0)
		return bytes

	func _op(op: int, a: int, b: int) -> MouseScript:
		bytes.append_array(PackedByteArray([op, a & 0xFF, a >> 8 & 0xFF, b & 0xFF, b >> 8 & 0xFF]))
		return self


## What an editor case does and when (seconds from starting DOSBox): its input,
## the capture with cycling off, the first cycling capture (none without
## cycling), the last moment to wait for the saved file.
class EditorPlan:
	extends RefCounted
	var input: PackedByteArray
	var still: float
	var cycling: float
	var done: float


## Load (`l`, Enter on the first file), menus off (F10), pointer to pixel (1, 1),
## cycling on and off (Tab), menus back, save as BACK.LBM. Deluxe Paint II's
## Save is in its File menu (pressed on the title at pixel 37, 5, released on the
## item at 60, 30, in both modes); Deluxe Paint Animation's is Shift+S. For a PCX,
## Deluxe Paint Animation's load requester is first switched to PCX (its radio
## button at pixel 155, 33), and its save keeps that: BACK.PCX. Without cycling,
## no Tab: Deluxe Paint Animation's own default ranges would turn a picture that
## has none. The times leave room for the editors' lag at EDITOR_CYCLES.
static func _plan_of(case: Case) -> EditorPlan:
	var plan: EditorPlan = EditorPlan.new()
	var script: MouseScript = MouseScript.new()
	if case.editor == &"dp2":
		script.at(6).key(ord("l")).at(7.5).key(KEY_ENTER).at(11).key(KEY_F10).at(11.5).move(8, 8)
		script.at(17).key(KEY_TAB).at(23).key(KEY_TAB).at(24).key(KEY_F10)
		script.at(26).move(296, 40).at(26.5).buttons(1).at(27.5).move(400, 160).at(28.5).move(480, 240)
		script.at(29).buttons(0).at(33).text("back").key(KEY_ENTER)
		plan.still = 15.0
		plan.cycling = 20.0
	else:
		var late: float = 0.0
		script.at(5).move(1200, 800).at(6).key(ord("l"))
		if case.format == &"vga_pcx":
			script.at(9).move(1240, 264).at(9.5).buttons(1).at(10).buttons(0)
			late = 4.0
		script.at(9 + late).key(KEY_ENTER).at(13 + late).key(KEY_F10).at(13.5 + late).move(8, 8)
		if case.cycling:
			script.at(19 + late).key(KEY_TAB).at(26 + late).key(KEY_TAB)
		script.at(27 + late).key(KEY_F10).at(28 + late).move(1200, 800)
		script.at(30 + late).key(ord("S")).at(35 + late).text("back").key(KEY_ENTER)
		plan.still = 16.5 + late
		plan.cycling = 22.0 + late
	plan.input = script.ended()
	plan.done = 55.0
	return plan


## An editor case: the editor loads CASE.LBM (or .PCX); the picture must match
## with cycling off (the pointer's corner not compared), cycle as PixelForge's
## (_cycling_verdict(), when it has a range), and come back from the editor's save
## the same (_saved_back()).
func _in_editor(case: Case, session: EditorSession, shown: AttributePicture, colors: PackedColorArray,
		cycle: CycleRange, drive: String) -> String:
	var plan: EditorPlan = _plan_of(case)
	var file: FileAccess = FileAccess.open(drive.path_join("MSCRIPT.BIN"), FileAccess.WRITE)
	file.store_buffer(plan.input)
	file.close()
	var frames: Array[PackedColorArray] = _frames(shown, colors, cycle)
	var process: int = OS.create_process(_dosbox, PackedStringArray(["-conf", _config(case, drive), "-noconsole"]))
	if process <= 0:
		return "ERROR: DOSBox did not start"
	var started: int = Time.get_ticks_msec()
	_skip = POINTER
	var still: Found = null
	for late: float in [0.0, 1.0, 2.0]:
		_wait_until(started, plan.still + late)
		var shot: Image = _capture(process, _out.path_join(case.name + "_still.png"), shown.size)
		if shot != null:
			still = _compare(shot, shown.size, frames[0], null)
			if still != null and still.wrong == 0:
				break
	var first: Seen = null
	var second: Seen = null
	if case.cycling:
		_wait_until(started, plan.cycling)
		first = _capture_offset(process, case.name + "_cycling_1.png", shown.size, frames)
	if first != null:
		OS.delay_msec(maxi(0, first.msec + roundi(CYCLE_GAP * 1000.0) - Time.get_ticks_msec()))
		second = _capture_offset(process, case.name + "_cycling_2.png", shown.size, frames)
	_skip = Rect2i()
	var back: String = drive.path_join("BACK." + case.extension().to_upper())
	var last: int = -1
	while Time.get_ticks_msec() - started < roundi(plan.done * 1000.0) and OS.is_process_running(process):
		var length: int = FileAccess.get_size(back) if FileAccess.file_exists(back) else -1
		if length > 0 and length == last:
			break
		last = length
		OS.delay_msec(700)
	OS.kill(process)
	if still == null:
		return "ERROR: no picture found in DOSBox's window (%s_still.png)" % case.name
	if still.wrong != 0:
		var diff: Image = Image.create_empty(shown.size.x, shown.size.y, false, Image.FORMAT_RGB8)
		var shot_again: Image = Image.load_from_file(_out.path_join(case.name + "_still.png"))
		shot_again.convert(Image.FORMAT_RGB8)
		_skip = POINTER
		_compare(shot_again, shown.size, frames[0], diff)
		_skip = Rect2i()
		diff.save_png(_out.path_join(case.name + "_diff.png"))
		return "FAILED: loaded, %d of %d pixels differ, first %s" % [still.wrong, shown.size.x * shown.size.y,
			still.first_wrong]
	var cycling: String = "no range"
	if case.cycling:
		var verdict: String = _cycling_verdict(first, second, shown.size, cycle)
		if not verdict.begins_with("ok"):
			return "FAILED: cycling: " + verdict.trim_prefix("FAILED: ")
		cycling = verdict.get_slice("; ", 1)
	if not FileAccess.file_exists(back):
		return "FAILED: shown as PixelForge's, but the editor saved no %s (%s_*.png)" % [back.get_file(), case.name]
	var saved: String = _saved_back(case, session, cycle, back)
	if not saved.is_empty():
		return "FAILED: saved back: " + saved
	return "ok: shown exactly (%d pixels, %d under the pointer and the window's corners not compared); cycling: %s; %s" \
		% [shown.size.x * shown.size.y - still.hidden, still.hidden, cycling, "saved back the same"]


func _wait_until(started: int, seconds: float) -> void:
	OS.delay_msec(maxi(0, roundi(seconds * 1000.0) - (Time.get_ticks_msec() - started)))


## The editor's save opened in PixelForge: the same mode, every pixel's index,
## every colour (at the DAC's 6 bits) and the range (bounds, direction, speed
## within 0.1). A PCX opens without a target (any PC program makes them), so its
## colours are taken as the DAC would (each value >> 2). Empty when so.
static func _saved_back(case: Case, session: EditorSession, cycle: CycleRange, path: String) -> String:
	var back: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	var problem: String = back.import_picture(path)
	if not problem.is_empty():
		return "PixelForge could not open it: " + problem
	var mode: TargetMode = session.target_choice().mode
	var choice: TargetProfiles.Choice = back.target_choice()
	var pcx: bool = case.format == &"vga_pcx"
	if not pcx and (choice == null or choice.mode.id != case.mode_id):
		return "opened as %s, not %s" % [TargetCheck.target_text(back.document), case.mode_id]
	var before: AttributePicture = AttributePicture.of(session.document, mode)
	var after: AttributePicture = AttributePicture.of(back.document, mode)
	if after.size != before.size:
		return "%s instead of %s" % [after.size, before.size]
	var moved: int = 0
	for y: int in before.size.y:
		for x: int in before.size.x:
			if after.index_at(x, y) != before.index_at(x, y):
				moved += 1
	if moved > 0:
		return "%d pixels have other indices" % moved
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	var colors_back: PackedColorArray = back.document.get_palette().get_colors()
	if pcx:
		for index: int in colors_back.size():
			var color: Color = colors_back[index]
			colors_back[index] = VgaProfile.dac_color(color.r8 >> 2, color.g8 >> 2, color.b8 >> 2)
	for index: int in colors.size():
		if index >= colors_back.size():
			return "%d colours, not %d" % [colors_back.size(), colors.size()]
		if colors_back[index] != colors[index]:
			return "entry %d is #%06X, not #%06X" % [index, _hex(colors_back[index]), _hex(colors[index])]
	if not case.cycling:
		return ""
	for kept: CycleRange in back.document.cycle_ranges.get_ranges():
		if kept.active and kept.start_index == cycle.start_index and kept.end_index == cycle.end_index \
				and kept.direction == cycle.direction and absf(kept.speed - cycle.speed) <= 0.1:
			return ""
	return "the range %d-%d at %.1f is not among its ranges" % [cycle.start_index, cycle.end_index, cycle.speed]


# Finding and comparing the picture ------------------------------------------------------

## The picture fills the capture: the scale is its size over the picture's, and
## the offset (a title bar rounded by a pixel) the one that matches best near the
## top-left. Compares every pixel; draws `diff` when given (the expected colour
## where it matches, red where not).
func _compare(shot: Image, size: Vector2i, expected: PackedColorArray, diff: Image) -> Found:
	var data: PackedByteArray = shot.get_data()
	var width: int = shot.get_width()
	var height: int = shot.get_height()
	var scale: Vector2i = Vector2i(maxi(1, roundi(float(width) / size.x)), maxi(1, roundi(float(height) / size.y)))
	if width < size.x or height < size.y:
		return null
	var best: Found = null
	for dy: int in range(-scale.y, scale.y + 1):
		for dx: int in range(-scale.x, scale.x + 1):
			var origin: Vector2i = Vector2i(dx, dy)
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
			if seen == HIDDEN:
				best.hidden += 1
				if diff != null:
					diff.set_pixel(x, y, want)
				continue
			var same: bool = seen >= 0 and _close(seen, _hex(want))
			if not same:
				if best.wrong == 0:
					best.first_wrong = "at (%d, %d): #%06X instead of #%06X" % [x, y, maxi(seen, 0), _hex(want)]
				best.wrong += 1
				if diff == null and seen >= 0:
					_colour_errors[_hex(want)] = seen
			if diff != null:
				diff.set_pixel(x, y, want if same else Color.RED)
	return best


## Wrong pixels among a fixed sample of the picture.
func _sampled_wrong(data: PackedByteArray, width: int, height: int, origin: Vector2i, scale: Vector2i, size: Vector2i,
		expected: PackedColorArray) -> int:
	var wrong: int = 0
	for step: int in 600:
		var x: int = (step * 7919) % size.x
		@warning_ignore("integer_division")
		var y: int = (step * 104729 + step / 3) % size.y
		var seen: int = _at(data, width, height, origin, scale, Vector2i(x, y))
		if seen == HIDDEN:
			continue
		if seen < 0 or not _close(seen, _hex(expected[y * size.x + x])):
			wrong += 1
	return wrong


## The colour at the centre of VGA pixel `pixel`, -1 outside the capture, or
## HIDDEN in a rounded bottom corner of the window.
func _at(data: PackedByteArray, width: int, height: int, origin: Vector2i, scale: Vector2i, pixel: Vector2i) -> int:
	@warning_ignore("integer_division")
	var at: Vector2i = origin + pixel * scale + scale / 2
	if at.x < 0 or at.y < 0 or at.x >= width or at.y >= height:
		return -1
	if at.y >= height - CORNER and (at.x < CORNER or at.x >= width - CORNER):
		return HIDDEN
	if _skip.has_point(pixel):
		return HIDDEN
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

## Scenes in the mode's starting palette (the BIOS's colours); patterns in a
## palette of their own, every entry a distinct colour.
func _document_for(case: Case) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	if not session.new_target_document(VgaProfile.ID, case.mode_id, VgaProfile.SCREEN).is_empty():
		return null
	var palette: Palette = session.document.get_palette()
	if case.name.ends_with("_bands"):
		_bands(session)
		return session
	if case.pattern:
		var colors: PackedColorArray = PackedColorArray()
		for index: int in palette.size():
			# Hues around the wheel, three brightnesses, at the DAC's 6 bits.
			var hue: float = fmod(index * 0.618034, 1.0)
			colors.append(Palette.snap(Color.from_hsv(hue, 0.35 + 0.65 * float(index % 3) / 2.0,
				1.0 - 0.6 * float(index % 5) / 4.0), 6))
		colors[0] = Color.BLACK
		palette.set_colors(colors)
		_pattern(session, colors.size())
	else:
		_scene(session, palette.get_colors())
	return session


## Pure colour bands: red, green, blue and grey, top to bottom, each with all 64
## DAC levels left to right (entries 0-63 red, 64-127 green, 128-191 blue,
## 192-255 grey), so a capture shows what each level of each channel becomes.
func _bands(session: EditorSession) -> void:
	var colors: PackedColorArray = PackedColorArray()
	for band: int in 4:
		for level: int in 64:
			var value: float = level / 63.0
			var channels: Vector3 = Vector3(value, value, value) if band == 3 else Vector3(
				value if band == 0 else 0.0, value if band == 1 else 0.0, value if band == 2 else 0.0)
			colors.append(Palette.snap(Color(channels.x, channels.y, channels.z), 6))
	session.document.get_palette().set_colors(colors)
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var image: Image = layer.get_image()
	for y: int in size.y:
		for x: int in size.x:
			@warning_ignore("integer_division")
			image.set_pixel(x, y, IndexImage.encode(mini(y * 4 / size.y, 3) * 64 + mini(x * 64 / size.x, 63),
				IndexImage.OPAQUE))
	layer.set_image(image)


## What each band level shows as, from the capture of the bands case: one line
## per band, the channel's 8-bit value seen for levels 0, 8, ... 56, 63.
func _report_bands(shot: Image, found: Found, size: Vector2i) -> void:
	var data: PackedByteArray = shot.get_data()
	var names: PackedStringArray = ["red", "green", "blue", "grey"]
	for band: int in 4:
		var line: PackedStringArray = []
		for level: int in [0, 8, 16, 24, 32, 40, 48, 56, 63]:
			@warning_ignore("integer_division")
			var pixel: Vector2i = Vector2i(level * size.x / 64 + 2, band * size.y / 4 + 25)
			var seen: int = _at(data, shot.get_width(), shot.get_height(), found.origin, found.scale, pixel)
			var want: int = roundi(level * 255.0 / 63.0)
			line.append("%d:%d->#%06X" % [level, want, seen])
		print("  %-5s %s" % [names[band], "  ".join(line)])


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
			@warning_ignore("integer_division")
			if (x * 40 / size.x + y * 32 / size.y) % 7 == 0:
				color = Color.WHITE
			image.set_pixel(x, y, IndexImage.encode(Oklab.nearest(color, colors), IndexImage.OPAQUE))
	layer.set_image(image)


## Every entry in every column and line (and so every plane, and every bit of a
## 12h plane, in every place): single-pixel diagonals of all `count` entries,
## shifted every 8 pixels.
func _pattern(session: EditorSession, count: int) -> void:
	var layer: Layer = session.get_active_layer()
	var size: Vector2i = session.document.size
	var image: Image = layer.get_image()
	for y: int in size.y:
		for x: int in size.x:
			@warning_ignore("integer_division")
			var index: int = (x + y * 3 + x / 8 + (y / 8) * 5) % count
			image.set_pixel(x, y, IndexImage.encode(index, IndexImage.OPAQUE))
	layer.set_image(image)
