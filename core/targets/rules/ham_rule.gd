class_name HamRule
extends TargetRule
## Hold-and-modify, HAM6 (M7-20, the Amiga): each pixel is one of 16 base colours
## (palette entries 0-15), or the colour of the pixel to its left with one channel
## (red, green or blue, 4 bits each) changed. The first pixel of a row starts
## from entry 0's colour (COLOR00).
##
## Pixels are palette entries like any others (up to 256, at 4 bits per channel):
## the rule looks at their colours. A pixel breaks it when its colour is no base
## colour and differs from its left neighbour's colour in two or three channels.
## When every pixel keeps the rule, the hardware shows exactly the colours drawn
## (each pixel's left neighbour then shows its own colour), so a pixel's place is
## the pixel itself; changing a pixel can break or mend the one to its right, so
## places() takes a pixel either side.
##
## HAM6 codes (encode_row()): 0-15 base entry, 0x10 | v blue, 0x20 | v red,
## 0x30 | v green.

const BASES: int = 16
const CODE_BLUE: int = 0x10
const CODE_RED: int = 0x20
const CODE_GREEN: int = 0x30
## The channels a pixel can change: red, green, blue.
const CHANNELS: PackedInt32Array = [0xF00, 0x0F0, 0x00F]
const MESSAGE: String = "HAM: two or three channels change from the pixel to the left."


## The palette seen as HAM sees it: each entry's colour as a 12-bit key
## (r << 8 | g << 4 | b), the base colours, and which entries hold each pair of
## channels, to find the entries a pixel can reach from its left neighbour fast.
class Lookup:
	extends RefCounted
	var keys: PackedInt32Array = PackedInt32Array()
	## Base entry by key (the first base entry of that colour).
	var base_of: Dictionary[int, int] = {}
	## The colour the first pixel of a row starts from (entry 0's).
	var start: int = 0
	var labs: PackedVector3Array = PackedVector3Array()
	## Entries by their green and blue (red can change), red and blue, red and green.
	var by_gb: Dictionary[int, PackedInt32Array] = {}
	var by_rb: Dictionary[int, PackedInt32Array] = {}
	var by_rg: Dictionary[int, PackedInt32Array] = {}
	var bases: PackedInt32Array = PackedInt32Array()

	func _init(colors: PackedColorArray, usable: int = -1) -> void:
		var count: int = colors.size() if usable < 0 else mini(usable, colors.size())
		for index: int in colors.size():
			keys.append(HamRule.key_of(colors[index]))
			labs.append(Oklab.from_color(colors[index]))
		start = keys[0] if not keys.is_empty() else 0
		for index: int in count:
			var key: int = keys[index]
			if index < BASES:
				bases.append(index)
				if not base_of.has(key):
					base_of[key] = index
			_add(by_gb, key & 0xFF, index)
			_add(by_rb, key & 0xF0F, index)
			_add(by_rg, key & 0xFF0, index)

	## Whether a pixel of colour `key` keeps the rule after a pixel of `left`.
	func allows(left: int, key: int) -> bool:
		return base_of.has(key) or HamRule.changed_channels(left, key) <= 1

	## The key of entry `index` (black past the palette).
	func key_at(index: int) -> int:
		return keys[index] if index < keys.size() else 0

	## The entries a pixel can show after a pixel of colour `left`.
	func reachable(left: int) -> PackedInt32Array:
		var found: PackedInt32Array = bases.duplicate()
		if by_gb.has(left & 0xFF):
			found.append_array(by_gb[left & 0xFF])
		if by_rb.has(left & 0xF0F):
			found.append_array(by_rb[left & 0xF0F])
		if by_rg.has(left & 0xFF0):
			found.append_array(by_rg[left & 0xFF0])
		return found

	## Of the entries reachable after `left`, the one closest to `wanted` (OKLab).
	func nearest(left: int, wanted: Vector3) -> int:
		var best: int = 0
		var best_distance: float = INF
		for index: int in reachable(left):
			var distance: float = labs[index].distance_squared_to(wanted)
			if distance < best_distance:
				best_distance = distance
				best = index
		return best

	static func _add(into: Dictionary[int, PackedInt32Array], key: int, index: int) -> void:
		if not into.has(key):
			into[key] = PackedInt32Array()
		var list: PackedInt32Array = into[key]
		list.append(index)
		into[key] = list


func _init(rule_name: String = "Hold-and-modify") -> void:
	name = rule_name
	uses_colors = true


## A colour as a 12-bit key, 4 bits per channel.
static func key_of(color: Color) -> int:
	return roundi(color.r * 15.0) << 8 | roundi(color.g * 15.0) << 4 | roundi(color.b * 15.0)


## The colour of a 12-bit key.
static func color_of(key: int) -> Color:
	return Color8((key >> 8 & 15) * 17, (key >> 4 & 15) * 17, (key & 15) * 17)


## How many channels differ between two keys.
static func changed_channels(a: int, b: int) -> int:
	var diff: int = a ^ b
	return int(diff & 0xF00 != 0) + int(diff & 0x0F0 != 0) + int(diff & 0x00F != 0)


## A pixel and the one either side of it: changing a pixel can break or mend the
## pixel to its right.
func places(area: Rect2i, picture_size: Vector2i) -> Rect2i:
	return area.grow_individual(1, 0, 1, 0).intersection(Rect2i(Vector2i.ZERO, picture_size))


func check(picture: Image, background: int, area: Rect2i,
		colors: PackedColorArray = PackedColorArray()) -> Array[TargetClash]:
	var clashes: Array[TargetClash] = []
	var lookup: Lookup = Lookup.new(colors)
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var whole: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, picture.get_size()))
	for y: int in range(whole.position.y, whole.end.y):
		var first: int = -1
		var left: int = lookup.start if whole.position.x == 0 \
			else lookup.key_at(TargetRule.index_at(data, width, whole.position.x - 1, y, background))
		for x: int in range(whole.position.x, whole.end.x):
			var key: int = lookup.key_at(TargetRule.index_at(data, width, x, y, background))
			var broken: bool = not lookup.allows(left, key)
			left = key
			if broken and first < 0:
				first = x
			elif not broken and first >= 0:
				clashes.append(TargetClash.new(Rect2i(first, y, x - first, 1), MESSAGE))
				first = -1
		if first >= 0:
			clashes.append(TargetClash.new(Rect2i(first, y, whole.end.x - first, 1), MESSAGE))
	return clashes


func refusal(shown: Callable, picture_size: Vector2i, background: int, pixel: Vector2i, index: int,
		colors: PackedColorArray = PackedColorArray()) -> String:
	return judge(shown, picture_size, background, colors).refusal(pixel, index)


## Keeps the palette's lookup for the whole stroke.
func judge(shown: Callable, picture_size: Vector2i, background: int,
		colors: PackedColorArray = PackedColorArray()) -> RuleJudge:
	return HamJudge.new(self, shown, picture_size, background, colors)


## Each broken pixel, left to right, takes the entry closest to its colour among
## those it can reach from the colour to its left; the row goes on to the right
## while pixels the change broke are mended too.
func fix(picture: Image, colors: PackedColorArray, background: int, area: Rect2i) -> int:
	var lookup: Lookup = Lookup.new(colors)
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var whole: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, picture.get_size()))
	var rows: int = 0
	for y: int in range(whole.position.y, whole.end.y):
		var left: int = lookup.start if whole.position.x == 0 \
			else lookup.key_at(TargetRule.index_at(data, width, whole.position.x - 1, y, background))
		var changed: bool = false
		for x: int in range(whole.position.x, width):
			var index: int = TargetRule.index_at(data, width, x, y, background)
			var key: int = lookup.key_at(index)
			if lookup.allows(left, key):
				left = key
				if x >= whole.end.x:
					# Unchanged from here on: every later pixel keeps its left neighbour.
					break
				continue
			var wanted: Vector3 = lookup.labs[index] if index < lookup.labs.size() else Vector3.ZERO
			var chosen: int = lookup.nearest(left, wanted)
			var at: int = (y * width + x) * 2
			data[at] = chosen
			data[at + 1] = IndexImage.OPAQUE
			left = lookup.key_at(chosen)
			changed = true
		if changed:
			rows += 1
	if rows > 0:
		picture.set_data(width, picture.get_height(), false, IndexImage.FORMAT, data)
	return rows


## Each row left to right: the entry closest to the full-colour pixel among those
## reachable from the colour to its left (no dithering).
func convert(rgb: Image, colors: PackedColorArray, usable: int, _background: int, into: Image,
		_dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE) -> void:
	var lookup: Lookup = Lookup.new(colors, usable)
	var source: Image = rgb.duplicate() as Image
	source.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = source.get_data()
	var size: Vector2i = into.get_size()
	var data: PackedByteArray = into.get_data()
	for y: int in size.y:
		var left: int = lookup.start
		for x: int in size.x:
			var at: int = (y * size.x + x) * 4
			var wanted: Vector3 = Oklab.from_color(Color8(pixels[at], pixels[at + 1], pixels[at + 2]))
			var chosen: int = lookup.nearest(left, wanted)
			data[(y * size.x + x) * 2] = chosen
			data[(y * size.x + x) * 2 + 1] = IndexImage.OPAQUE
			left = lookup.key_at(chosen)
	into.set_data(size.x, size.y, false, IndexImage.FORMAT, data)


## One row's HAM6 codes (see the class notes) for the entries `indices`, or -1
## where a pixel breaks the rule. A base colour is written as its base entry; a
## pixel the same colour as its left neighbour changes blue to the same value.
static func encode_row(indices: PackedInt32Array, lookup: Lookup) -> PackedInt32Array:
	var codes: PackedInt32Array = PackedInt32Array()
	var left: int = lookup.start
	for index: int in indices:
		var key: int = lookup.key_at(index)
		var diff: int = left ^ key
		if lookup.base_of.has(key):
			codes.append(lookup.base_of[key])
		elif diff == 0 or diff & 0xFF0 == 0:
			codes.append(CODE_BLUE | (key & 15))
		elif diff & 0x0FF == 0:
			codes.append(CODE_RED | (key >> 8 & 15))
		elif diff & 0xF0F == 0:
			codes.append(CODE_GREEN | (key >> 4 & 15))
		else:
			codes.append(-1)
		left = key
	return codes


## The colours (12-bit keys) a row of HAM6 codes shows, from base colours `bases`
## (keys; the row starts from the first).
static func decode_row(codes: PackedInt32Array, bases: PackedInt32Array) -> PackedInt32Array:
	var shown: PackedInt32Array = PackedInt32Array()
	var current: int = bases[0] if not bases.is_empty() else 0
	for code: int in codes:
		var value: int = code & 15
		match code >> 4:
			0:
				current = bases[value] if value < bases.size() else 0
			1:
				current = (current & 0xFF0) | value
			2:
				current = (current & 0x0FF) | value << 8
			_:
				current = (current & 0xF0F) | value << 4
		shown.append(current)
	return shown


## A palette for converting `rgb` (RGBA8) to HAM: 16 base colours for the picture
## (Quantizer), then the colours a HAM encoding free to use all 4,096 would
## change to most often, up to `count` entries in all. At 4 bits per channel.
static func palette_for_picture(rgb: Image, count: int = 256) -> PackedColorArray:
	var bases: PackedColorArray = PackedColorArray()
	for color: Color in Quantizer.palette_for(rgb, BASES):
		bases.append(color_of(key_of(color)))
	while bases.size() < BASES:
		bases.append(Color.BLACK)
	var base_keys: PackedInt32Array = PackedInt32Array()
	var base_labs: PackedVector3Array = PackedVector3Array()
	for color: Color in bases:
		base_keys.append(key_of(color))
		base_labs.append(Oklab.from_color(color))
	var source: Image = rgb.duplicate() as Image
	source.convert(Image.FORMAT_RGBA8)
	var pixels: PackedByteArray = source.get_data()
	var labs: Dictionary[int, Vector3] = {}
	var counts: Dictionary[int, int] = {}
	for y: int in source.get_height():
		var left: int = base_keys[0]
		for x: int in source.get_width():
			var at: int = (y * source.get_width() + x) * 4
			var color: Color = Color8(pixels[at], pixels[at + 1], pixels[at + 2])
			var wanted: Vector3 = Oklab.from_color(color)
			var target: int = key_of(color)
			var best: int = base_keys[0]
			var best_distance: float = INF
			for base: int in BASES:
				var distance: float = base_labs[base].distance_squared_to(wanted)
				if distance < best_distance:
					best_distance = distance
					best = base_keys[base]
			var modified: bool = false
			for change: int in CHANNELS:
				var key: int = (left & ~change) | (target & change)
				if not labs.has(key):
					labs[key] = Oklab.from_color(color_of(key))
				var distance: float = labs[key].distance_squared_to(wanted)
				if distance < best_distance:
					best_distance = distance
					best = key
					modified = true
			if modified and not base_keys.has(best):
				if counts.has(best):
					counts[best] += 1
				else:
					counts[best] = 1
			left = best
	var ranked: Array[int] = []
	for key: int in counts:
		ranked.append(key)
	ranked.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var result: PackedColorArray = bases.duplicate()
	for key: int in ranked.slice(0, maxi(0, count - BASES)):
		result.append(color_of(key))
	return result


## Strict mode: a write is refused when it breaks its pixel, or the one to its
## right, while that pixel keeps the rule now.
class HamJudge extends RuleJudge:
	var _lookup: Lookup

	func _init(rule: TargetRule, shown: Callable, picture_size: Vector2i, background: int,
			colors: PackedColorArray) -> void:
		super(rule, shown, picture_size, background, colors)
		_lookup = Lookup.new(colors)

	func refusal(pixel: Vector2i, index: int) -> String:
		var left: int = _lookup.start if pixel.x == 0 else _lookup.key_at(_index(pixel.x - 1, pixel.y))
		var old: int = _lookup.key_at(_index(pixel.x, pixel.y))
		var key: int = _lookup.key_at(index)
		if _lookup.allows(left, old) and not _lookup.allows(left, key):
			return MESSAGE
		if pixel.x + 1 < _size.x:
			var right: int = _lookup.key_at(_index(pixel.x + 1, pixel.y))
			if _lookup.allows(old, right) and not _lookup.allows(key, right):
				return MESSAGE
		return ""

	func _index(x: int, y: int) -> int:
		var shown_index: int = _shown.call(x, y)
		return shown_index
