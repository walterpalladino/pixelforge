extends SceneTree
## L-08 dithering bench: converts a fixed set of test pictures to the retro
## targets with every dithering method and measures each result, so a change to
## conversion can be compared by numbers as well as by eye.
##
## The pictures are drawn here (no files needed): gradients, a painted scene, a
## noise terrain, pixel art with outlines, thin lines. Each is drawn at 640×400,
## shrunk to the screen by averaging and boosted, as Prepare for dithering does;
## that is the source every method is measured against.
##
## For each result it prints:
## - error: the mean OKLab difference (× 100) between source and result when both
##   are blurred (binomial 5×5 in linear light), roughly how far apart they look
##   at 1×. Lower is better.
## - grain: how much more the result differs from its own blur than the source
##   does (× 100): the noise the dithering adds. Lower is calmer.
## - ms: conversion time.
## Pixels wider than tall (C64 multicolour) are doubled across before measuring,
## as they are seen.
##
## It also writes one sheet per target (source, then one column per method, one
## row per picture, at 2×) to the output folder.
##   "$GODOT_BIN" --headless --path . --script res://tools/check_dithering.gd -- [--out=DIR] [--only=WORD]
## --only keeps the targets and pictures whose name contains WORD (repeatable).

const DRAW_SIZE: Vector2i = Vector2i(640, 400)
const METHODS: Array[ColorMapper.Dithering] = [ColorMapper.Dithering.NONE, ColorMapper.Dithering.ORDERED,
	ColorMapper.Dithering.FLOYD_STEINBERG, ColorMapper.Dithering.CHECKERBOARD]
const METHOD_NAMES: PackedStringArray = ["none", "ordered", "floyd", "checker"]
const PICTURES: PackedStringArray = ["gradients", "scene", "terrain", "pixelart", "lines"]
const BLUR: PackedFloat32Array = [1.0 / 16.0, 4.0 / 16.0, 6.0 / 16.0, 4.0 / 16.0, 1.0 / 16.0]
const SHEET_SCALE: int = 2
const GAP: int = 4


class Target:
	var name: String
	var profile_id: StringName
	var mode_id: StringName
	var screen_id: StringName
	## A palette larger than the mode's, so the mode chooses its own (free palettes).
	var choose: bool

	func _init(target_name: String, profile: StringName, mode: StringName, screen: StringName,
			choose_palette: bool = false) -> void:
		name = target_name
		profile_id = profile
		mode_id = mode
		screen_id = screen
		choose = choose_palette


var _only: PackedStringArray = []
var _out: String = ""


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			_only.append(argument.trim_prefix("--only="))
	if _out.is_empty():
		_out = OS.get_cache_dir().path_join("pixelforge_dithering")
	DirAccess.make_dir_recursive_absolute(_out)
	_run()
	quit(0)


func _targets() -> Array[Target]:
	return [
		Target.new("spectrum", ZxSpectrumProfile.ID, &"screen", &"screen"),
		Target.new("c64_hires", C64Profile.ID, &"hires", &"screen"),
		Target.new("c64_multi", C64Profile.ID, &"multicolor", &"screen"),
		Target.new("amiga_32", AmigaProfile.ID, AmigaProfile.LOWRES, AmigaProfile.PAL, true),
	]


func _wanted(target: String, picture: String) -> bool:
	if _only.is_empty():
		return true
	var target_named: bool = false
	var picture_named: bool = false
	var any_target: bool = false
	var any_picture: bool = false
	for word: String in _only:
		var is_target: bool = false
		for each: Target in _targets():
			is_target = is_target or each.name.contains(word)
		if is_target:
			any_target = true
			target_named = target_named or target.contains(word)
		else:
			any_picture = true
			picture_named = picture_named or picture.contains(word)
	return (target_named or not any_target) and (picture_named or not any_picture)


func _run() -> void:
	var drawn: Dictionary[String, Image] = {}
	for picture: String in PICTURES:
		drawn[picture] = _draw(picture)
	print("%-10s %-10s %s" % ["target", "picture", "  ".join(_header())])
	var totals: Dictionary[String, PackedFloat32Array] = {}
	for target: Target in _targets():
		var profile: TargetProfile = TargetProfiles.find(target.profile_id)
		var mode: TargetMode = profile.get_mode(target.mode_id)
		var screen: TargetScreen = mode.get_screen(target.screen_id)
		var document: Document = profile.make_document(target.mode_id, target.screen_id)
		var widen: int = maxi(1, roundi(screen.pixel_aspect)) if screen.pixel_aspect > 1.5 else 1
		var cells_of_sheet: Array[Image] = []
		for picture: String in PICTURES:
			if not _wanted(target.name, picture):
				continue
			var source: Image = PicturePrep.boosted(PicturePrep.downscaled(drawn[picture], screen.size))
			var start_palette: Palette = Palette.grayscale(256) if target.choose else document.get_palette()
			var palette: Palette = mode.palette_for(source, start_palette)
			var colors: PackedColorArray = palette.get_colors()
			var background: int = mini(document.background_index, colors.size() - 1)
			var seen_source: Image = _widened(source, widen)
			cells_of_sheet.append(seen_source)
			var cells: PackedStringArray = []
			for at: int in METHODS.size():
				var started: int = Time.get_ticks_usec()
				var converted: Image = mode.convert(source, palette, background, METHODS[at])
				var took: float = (Time.get_ticks_usec() - started) / 1000.0
				var seen: Image = _widened(_rgb_of(converted, colors), widen)
				var error: float = _error(seen_source, seen)
				var grain: float = _grain(seen_source, seen)
				cells.append("%5.2f %5.2f %6.0f" % [error, grain, took])
				var key: String = "%s %s" % [target.name, METHOD_NAMES[at]]
				if not totals.has(key):
					totals[key] = PackedFloat32Array([0.0, 0.0, 0.0])
				totals[key][0] += error
				totals[key][1] += grain
				totals[key][2] += 1.0
				cells_of_sheet.append(seen)
			print("%-10s %-10s %s" % [target.name, picture, "  ".join(cells)])
		if not cells_of_sheet.is_empty():
			var sheet: String = _out.path_join("%s.png" % target.name)
			_sheet(cells_of_sheet, METHODS.size() + 1).save_png(sheet)
	print("")
	print("Mean per target and method (error, grain):")
	for key: String in totals:
		var sums: PackedFloat32Array = totals[key]
		print("  %-20s %5.2f %5.2f" % [key, sums[0] / sums[2], sums[1] / sums[2]])
	print("Sheets in %s" % _out)


func _header() -> PackedStringArray:
	var header: PackedStringArray = []
	for name_of: String in METHOD_NAMES:
		header.append("%-18s" % (name_of + " err grain ms"))
	return header


# Measuring -------------------------------------------------------------------------

## The picture in linear light, 3 floats per pixel.
static func _linear(picture: Image) -> PackedFloat32Array:
	var data: PackedByteArray = picture.get_data()
	var count: int = picture.get_width() * picture.get_height()
	var table: PackedFloat32Array = PackedFloat32Array()
	table.resize(256)
	for level: int in 256:
		var value: float = level / 255.0
		table[level] = value / 12.92 if value <= 0.04045 else pow((value + 0.055) / 1.055, 2.4)
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(count * 3)
	for at: int in count:
		for channel: int in 3:
			result[at * 3 + channel] = table[data[at * 4 + channel]]
	return result


## Binomial 5×5 blur of linear pixels, edges repeated.
static func _blurred(pixels: PackedFloat32Array, size: Vector2i) -> PackedFloat32Array:
	var across: PackedFloat32Array = PackedFloat32Array()
	across.resize(pixels.size())
	for y: int in size.y:
		for x: int in size.x:
			for channel: int in 3:
				var sum: float = 0.0
				for tap: int in 5:
					var from: int = clampi(x + tap - 2, 0, size.x - 1)
					sum += pixels[(y * size.x + from) * 3 + channel] * BLUR[tap]
				across[(y * size.x + x) * 3 + channel] = sum
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(pixels.size())
	for y: int in size.y:
		for x: int in size.x:
			for channel: int in 3:
				var sum: float = 0.0
				for tap: int in 5:
					var from: int = clampi(y + tap - 2, 0, size.y - 1)
					sum += across[(from * size.x + x) * 3 + channel] * BLUR[tap]
				result[(y * size.x + x) * 3 + channel] = sum
	return result


## OKLab of linear pixels.
static func _labs(pixels: PackedFloat32Array) -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	result.resize(pixels.size() / 3)
	for at: int in result.size():
		var r: float = pixels[at * 3]
		var g: float = pixels[at * 3 + 1]
		var b: float = pixels[at * 3 + 2]
		var l: float = pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1.0 / 3.0)
		var m: float = pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1.0 / 3.0)
		var s: float = pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1.0 / 3.0)
		result[at] = Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
			1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
			0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
	return result


static func _mean_distance(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var sum: float = 0.0
	for at: int in a.size():
		sum += a[at].distance_to(b[at])
	return sum / maxi(1, a.size()) * 100.0


static func _error(source: Image, result: Image) -> float:
	var size: Vector2i = source.get_size()
	return _mean_distance(_labs(_blurred(_linear(source), size)), _labs(_blurred(_linear(result), size)))


static func _grain(source: Image, result: Image) -> float:
	var size: Vector2i = source.get_size()
	var own: PackedFloat32Array = _linear(result)
	var plain: PackedFloat32Array = _linear(source)
	var added: float = _mean_distance(_labs(own), _labs(_blurred(own, size)))
	var there: float = _mean_distance(_labs(plain), _labs(_blurred(plain, size)))
	return maxf(0.0, added - there)


# Pictures --------------------------------------------------------------------------

static func _rgb_of(picture: Image, colors: PackedColorArray) -> Image:
	var size: Vector2i = picture.get_size()
	var result: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in size.y:
		for x: int in size.x:
			result.set_pixel(x, y, colors[IndexImage.get_index(picture, x, y)])
	return result


static func _widened(picture: Image, times: int) -> Image:
	if times == 1:
		return picture
	var result: Image = picture.duplicate() as Image
	result.resize(picture.get_width() * times, picture.get_height(), Image.INTERPOLATE_NEAREST)
	return result


## `pictures` in rows of `columns`, at SHEET_SCALE.
static func _sheet(pictures: Array[Image], columns: int) -> Image:
	var cell: Vector2i = pictures[0].get_size() * SHEET_SCALE
	var rows: int = ceili(float(pictures.size()) / columns)
	var sheet: Image = Image.create_empty(columns * (cell.x + GAP) + GAP, rows * (cell.y + GAP) + GAP, false,
		Image.FORMAT_RGBA8)
	sheet.fill(Color(0.2, 0.2, 0.2))
	for at: int in pictures.size():
		var picture: Image = pictures[at].duplicate() as Image
		picture.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, cell),
			Vector2i(GAP + (at % columns) * (cell.x + GAP), GAP + (at / columns) * (cell.y + GAP)))
	return sheet


static func _draw(picture: String) -> Image:
	match picture:
		"gradients":
			return _gradients()
		"scene":
			return _scene()
		"terrain":
			return _terrain()
		"pixelart":
			return _pixel_art()
		_:
			return _lines()


static func _canvas() -> Image:
	return Image.create_empty(DRAW_SIZE.x, DRAW_SIZE.y, false, Image.FORMAT_RGBA8)


## Four bands: grey, hues, skin, sky; each left to right.
static func _gradients() -> Image:
	var image: Image = _canvas()
	var band: int = DRAW_SIZE.y / 4
	for y: int in DRAW_SIZE.y:
		for x: int in DRAW_SIZE.x:
			var t: float = float(x) / (DRAW_SIZE.x - 1)
			var color: Color
			match y / band:
				0:
					color = Color(t, t, t)
				1:
					color = Color.from_hsv(t, 0.8, 0.9)
				2:
					color = Color(0.25, 0.13, 0.08).lerp(Color(1.0, 0.85, 0.75), t)
				_:
					color = Color(0.05, 0.1, 0.35).lerp(Color(0.6, 0.85, 1.0), t)
			image.set_pixel(x, y, color)
	return image


## A sunset: sky, sun with a glow, three rows of hills, a shaded red ball.
static func _scene() -> Image:
	var image: Image = _canvas()
	var noise: PackedFloat32Array = _noise(DRAW_SIZE, 11)
	var sun: Vector2 = Vector2(480, 140)
	var ball: Vector2 = Vector2(160, 290)
	var light: Vector3 = Vector3(-0.5, -0.6, 0.62).normalized()
	for y: int in DRAW_SIZE.y:
		for x: int in DRAW_SIZE.x:
			var height: float = float(y) / DRAW_SIZE.y
			var color: Color = Color(0.1, 0.15, 0.45).lerp(Color(1.0, 0.6, 0.3), clampf(height / 0.6, 0.0, 1.0))
			var to_sun: float = Vector2(x, y).distance_to(sun)
			if to_sun < 40.0:
				color = Color(1.0, 0.95, 0.7)
			else:
				color = color.lerp(Color(1.0, 0.9, 0.6), clampf(1.0 - (to_sun - 40.0) / 120.0, 0.0, 1.0) * 0.6)
			var shade: float = noise[y * DRAW_SIZE.x + x]
			for hill: int in 3:
				var top: float = 230.0 + hill * 50.0 + sin(x * 0.012 + hill * 2.0) * 25.0 + sin(x * 0.031 + hill) * 10.0
				if y > top:
					var green: Color = Color(0.25, 0.5, 0.2).lerp(Color(0.05, 0.2, 0.1), hill / 2.0)
					color = green.lerp(Color(0.6, 0.7, 0.3), shade * 0.4)
			var offset: Vector2 = (Vector2(x, y) - ball) / 70.0
			if offset.length_squared() < 1.0:
				var normal: Vector3 = Vector3(offset.x, offset.y, sqrt(1.0 - offset.length_squared()))
				var lit: float = maxf(0.0, normal.dot(-light))
				var shine: float = pow(maxf(0.0, (2.0 * normal.dot(-light) * normal + light).z), 30.0)
				color = (Color(0.8, 0.1, 0.1) * (0.15 + 0.85 * lit)).lerp(Color.WHITE, shine)
				color.a = 1.0
			image.set_pixel(x, y, color)
	return image


## Value noise through a terrain ramp, lit from the top left.
static func _terrain() -> Image:
	var image: Image = _canvas()
	var noise: PackedFloat32Array = _noise(DRAW_SIZE, 5)
	var ramp: Array[Color] = [Color(0.05, 0.1, 0.4), Color(0.15, 0.4, 0.7), Color(0.85, 0.8, 0.55),
		Color(0.35, 0.65, 0.25), Color(0.1, 0.35, 0.15), Color(0.5, 0.45, 0.4), Color(0.95, 0.95, 1.0)]
	for y: int in DRAW_SIZE.y:
		for x: int in DRAW_SIZE.x:
			var value: float = noise[y * DRAW_SIZE.x + x]
			var place: float = clampf(value, 0.0, 0.999) * (ramp.size() - 1)
			var color: Color = ramp[floori(place)].lerp(ramp[floori(place) + 1], place - floori(place))
			var left: float = noise[y * DRAW_SIZE.x + maxi(0, x - 1)]
			var up: float = noise[maxi(0, y - 1) * DRAW_SIZE.x + x]
			var light: float = clampf(1.0 + (value - left + value - up) * 20.0, 0.6, 1.4)
			image.set_pixel(x, y, Color(color.r * light, color.g * light, color.b * light).clamp())
	return image


## Flat shapes with dark outlines and a lit side, drawn at 320×200 and doubled.
static func _pixel_art() -> Image:
	var small: Image = Image.create_empty(DRAW_SIZE.x / 2, DRAW_SIZE.y / 2, false, Image.FORMAT_RGBA8)
	small.fill(Color(0.55, 0.75, 0.95))
	small.fill_rect(Rect2i(0, 150, 320, 50), Color(0.45, 0.7, 0.3))
	var shapes: Array[Color] = [Color(0.95, 0.55, 0.1), Color(0.2, 0.7, 0.7), Color(0.9, 0.4, 0.6),
		Color(0.6, 0.35, 0.2), Color(0.95, 0.85, 0.3)]
	for at: int in shapes.size():
		var centre: Vector2 = Vector2(40 + at * 60, 110 + (at % 2) * 25)
		var radius: float = 18.0 + (at % 3) * 5.0
		for y: int in small.get_height():
			for x: int in small.get_width():
				var offset: Vector2 = Vector2(x, y) - centre
				var distance: float = offset.length()
				if distance < radius - 1.5:
					var lit: bool = offset.x + offset.y < -radius * 0.3
					small.set_pixel(x, y, shapes[at].lightened(0.3) if lit else shapes[at])
				elif distance < radius:
					small.set_pixel(x, y, Color(0.1, 0.08, 0.12))
	# A house: wall, roof, door, window.
	small.fill_rect(Rect2i(230, 40, 60, 40), Color(0.1, 0.08, 0.12))
	small.fill_rect(Rect2i(231, 41, 58, 38), Color(0.85, 0.8, 0.7))
	for row: int in 20:
		small.fill_rect(Rect2i(228 + row, 40 - row, 64 - row * 2, 1), Color(0.7, 0.2, 0.15))
	small.fill_rect(Rect2i(250, 60, 10, 19), Color(0.4, 0.25, 0.15))
	small.fill_rect(Rect2i(268, 50, 12, 10), Color(0.3, 0.5, 0.8))
	var image: Image = small.duplicate() as Image
	image.resize(DRAW_SIZE.x, DRAW_SIZE.y, Image.INTERPOLATE_NEAREST)
	return image


## Thin lines in several colours at several angles on white, and a dark panel
## with light lines (detail that cells and dithering can lose).
static func _lines() -> Image:
	var image: Image = _canvas()
	image.fill(Color.WHITE)
	image.fill_rect(Rect2i(320, 0, 320, 400), Color(0.1, 0.1, 0.2))
	var colors: Array[Color] = [Color.BLACK, Color(0.8, 0.1, 0.1), Color(0.1, 0.5, 0.1), Color(0.1, 0.2, 0.8),
		Color(0.9, 0.6, 0.1), Color(0.6, 0.2, 0.7)]
	for at: int in 12:
		var color: Color = colors[at % colors.size()]
		var angle: float = at * PI / 12.0
		var direction: Vector2 = Vector2(cos(angle), sin(angle))
		for half: int in 2:
			var centre: Vector2 = Vector2(160 + half * 320, 200)
			var line_color: Color = color if half == 0 else color.lightened(0.6)
			for step: int in 300:
				var point: Vector2 = centre + direction * (step - 150)
				for thick: int in 2:
					var x: int = roundi(point.x) + thick
					var y: int = roundi(point.y)
					if x >= half * 320 and x < half * 320 + 320 and y >= 0 and y < DRAW_SIZE.y:
						image.set_pixel(x, y, line_color)
	return image


## Fractal value noise in 0..1, 5 octaves, from a fixed seed.
static func _noise(size: Vector2i, seed_value: int) -> PackedFloat32Array:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var lattice: PackedFloat32Array = PackedFloat32Array()
	lattice.resize(257 * 257)
	for at: int in lattice.size():
		lattice[at] = random.randf()
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var sum: float = 0.0
			var weight: float = 0.5
			var scale: float = 1.0 / 64.0
			for _octave: int in 5:
				var fx: float = x * scale
				var fy: float = y * scale
				var ix: int = floori(fx)
				var iy: int = floori(fy)
				var tx: float = smoothstep(0.0, 1.0, fx - ix)
				var ty: float = smoothstep(0.0, 1.0, fy - iy)
				var a: float = lattice[(iy % 256) * 257 + ix % 256]
				var b: float = lattice[(iy % 256) * 257 + (ix + 1) % 256]
				var c: float = lattice[((iy + 1) % 256) * 257 + ix % 256]
				var d: float = lattice[((iy + 1) % 256) * 257 + (ix + 1) % 256]
				sum += weight * lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)
				weight *= 0.5
				scale *= 2.0
			result[y * size.x + x] = sum / 0.96875
	return result
