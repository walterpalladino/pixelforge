class_name ScreenCompare
extends RefCounted
## Compares an emulator's picture of the screen with the picture PixelForge
## exported (M7-14, docs/EMULATOR_CHECKS.md). Each screenshot pixel is taken as
## the nearest of the machine's palette colours; a pixel matches when that colour
## is the expected entry's colour (so entries with the same colour, such as the
## ZX Spectrum's two blacks, are one). Remembers the colours the emulator drew,
## to report those that differ from PixelForge's palette.

var colors: PackedColorArray
## Where the display window's top left corner is expected in the screenshot.
var window: Vector2i
## How far either way the window is searched for.
var search: int = 6

var _seen: Dictionary[int, Color] = {}
var _nearest: Dictionary[int, int] = {}


func _init(palette_colors: PackedColorArray, expected_window: Vector2i) -> void:
	colors = palette_colors
	window = expected_window


## Compares the screenshot `shot` with `expected` (one entry per screen pixel, row
## by row, `size` wide and high). `either`, when not empty, gives a second entry
## each pixel may show instead (the other half of a flash). `border` is the entry
## the border must show at (4, 4), or -1 to leave it. When something differs, a
## picture of the differences (red) goes to `diff_path`. A line for the report.
func compare(shot: Image, expected: PackedInt32Array, size: Vector2i, border: int, diff_path: String,
		either: PackedInt32Array = PackedInt32Array()) -> String:
	# The expected window, unless most of the picture is wrong there: then the
	# emulator may crop differently, and the window is searched for. (Searching
	# always would let a repeating pattern match a shifted window better than a
	# damaged picture matches the right one.)
	var best: Vector2i = window
	var samples: int = ceili(size.x / 4.0) * ceili(size.y / 4.0)
	if _sampled_wrong(shot, window, expected, either, size) * 4 > samples:
		var best_wrong: int = -1
		for dy: int in range(-search, search + 1):
			for dx: int in range(-search, search + 1):
				var at: Vector2i = window + Vector2i(dx, dy)
				var wrong: int = _sampled_wrong(shot, at, expected, either, size)
				if best_wrong < 0 or wrong < best_wrong:
					best_wrong = wrong
					best = at
	var diff: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var wrong_pixels: int = 0
	var first: String = ""
	for y: int in size.y:
		for x: int in size.x:
			var at: int = y * size.x + x
			var good: bool = _matches(shot, best + Vector2i(x, y), expected, either, at)
			diff.set_pixel(x, y, colors[expected[at]] if good else Color.RED)
			if not good:
				wrong_pixels += 1
				if first.is_empty():
					first = " first at %d, %d: %d instead of %d" % [x, y, entry(shot, best + Vector2i(x, y)), expected[at]]
	var border_note: String = ""
	if border >= 0 and not _same(entry(shot, Vector2i(4, 4)), border):
		border_note = ", border %d instead of %d" % [entry(shot, Vector2i(4, 4)), border]
	var where: String = "" if best == window else " (window at %d, %d)" % [best.x, best.y]
	if wrong_pixels == 0 and border_note.is_empty():
		return "ok: %d pixels match%s" % [size.x * size.y, where]
	diff.save_png(diff_path)
	return "FAILED: %d of %d pixels differ%s%s%s" % [wrong_pixels, size.x * size.y, first, border_note, where]


## The palette entry nearest the screenshot's pixel (-1 outside it).
func entry(shot: Image, pixel: Vector2i) -> int:
	if not Rect2i(Vector2i.ZERO, shot.get_size()).has_point(pixel):
		return -1
	var color: Color = shot.get_pixelv(pixel)
	var key: int = color.to_rgba32()
	if not _nearest.has(key):
		var index: int = Oklab.nearest(color, colors)
		_nearest[key] = index
		if not _seen.has(index):
			_seen[index] = color
	return _nearest[key]


## Lines saying how many colours were seen and which the emulator draws
## differently from `palette_name`.
func palette_report(emulator: String, palette_name: String) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray(["Colours seen: %d." % _seen.size()])
	var differences: PackedStringArray = PackedStringArray()
	for index: int in _seen:
		var seen: Color = _seen[index]
		if seen.to_html(false) != colors[index].to_html(false):
			differences.append("  entry %d: %s #%s, PixelForge #%s" % [index, emulator, seen.to_html(false),
				colors[index].to_html(false)])
	if differences.is_empty():
		lines.append("%s draws every colour seen as PixelForge's %s palette has it." % [emulator, palette_name])
	else:
		lines.append("%s draws these differently from %s (each still nearest its own entry):" % [emulator, palette_name])
		lines.append_array(differences)
	return lines


## How many of every 4th pixel each way differ with the window at `at`.
func _sampled_wrong(shot: Image, at: Vector2i, expected: PackedInt32Array, either: PackedInt32Array,
		size: Vector2i) -> int:
	var wrong: int = 0
	for y: int in range(0, size.y, 4):
		for x: int in range(0, size.x, 4):
			if not _matches(shot, at + Vector2i(x, y), expected, either, y * size.x + x):
				wrong += 1
	return wrong


func _matches(shot: Image, pixel: Vector2i, expected: PackedInt32Array, either: PackedInt32Array, at: int) -> bool:
	var got: int = entry(shot, pixel)
	if got < 0:
		return false
	return _same(got, expected[at]) or (not either.is_empty() and _same(got, either[at]))


func _same(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and colors[a] == colors[b]
