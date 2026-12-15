class_name ColorMapper
extends RefCounted
## Truecolour to palette indices (M5-12, M5-13): each pixel takes the entry that
## looks closest in OKLab, with optional dithering. Pixels under half opacity
## become transparent.
##
## The search keeps the palette sorted by lightness and stops once the lightness
## difference alone is farther than the best match, so it looks at a few entries
## instead of all 256; equal distances go to the lowest index, as Oklab.nearest()
## does. Results are cached per colour.
##
## Dithering works in OKLab too, the space the matching measures in, so a colour
## between two entries mixes them in the share that looks right (sRGB error with
## OKLab matching drifts):
## - ORDERED: Knoll's pattern dithering. For each colour, 16 picks: each the
##   entry nearest to the colour plus the error the picks so far leave, so
##   together they average to it. Sorted by lightness, the Bayer 4 × 4 rank of the
##   pixel (anchored to the picture's corner) chooses among them. Works for any
##   palette, mixes hues as well as lightness, and a palette colour picks itself
##   16 times, so it stays.
## - FLOYD_STEINBERG: each pixel's OKLab error goes 7/16 right, 3/16 down left,
##   5/16 down, 1/16 down right, in serpentine order (rows alternate direction);
##   the colour it carries stays within OKLab's range, so error cannot pile up
##   on colours the palette cannot reach. Transparent pixels neither take nor pass
##   on error.

enum Dithering { NONE, ORDERED, FLOYD_STEINBERG }

const DITHERING_NAMES: PackedStringArray = ["None", "Ordered (Bayer 4×4)", "Floyd-Steinberg"]
const OPAQUE_FROM: int = 128
## Picks per colour in an ordered-dither plan: one per Bayer 4 × 4 rank.
const PLAN_SIZE: int = 16
## The OKLab values sRGB colours span (a little wider).
const LAB_LOW: Vector3 = Vector3(0.0, -0.25, -0.32)
const LAB_HIGH: Vector3 = Vector3(1.0, 0.28, 0.2)

var _colors: PackedColorArray
## The palette sorted by lightness: OKLab values, their L, their palette index.
var _labs: PackedVector3Array = PackedVector3Array()
var _lightness: PackedFloat64Array = PackedFloat64Array()
var _indices: PackedInt32Array = PackedInt32Array()
## OKLab by palette index.
var _by_index: PackedVector3Array = PackedVector3Array()
var _cache: Dictionary[int, int] = {}
var _lab_cache: Dictionary[int, Vector3] = {}
## Knoll plans by colour: 16 indices, sorted by lightness.
var _plans: Dictionary[int, PackedByteArray] = {}


## Maps to the first `count` entries of `colors` (all when -1).
func _init(colors: PackedColorArray, count: int = -1) -> void:
	_colors = colors.slice(0, colors.size() if count < 0 else mini(count, colors.size()))
	var order: Array[int] = []
	for index: int in _colors.size():
		order.append(index)
	var labs: Array[Vector3] = []
	for color: Color in _colors:
		labs.append(Oklab.from_color(color))
		_by_index.append(labs[labs.size() - 1])
	order.sort_custom(func(a: int, b: int) -> bool:
		return labs[a].x < labs[b].x or (labs[a].x == labs[b].x and a < b))
	for index: int in order:
		_labs.append(labs[index])
		_lightness.append(labs[index].x)
		_indices.append(index)


## The index of the entry that looks closest to `color`.
func nearest(color: Color) -> int:
	return nearest_rgb(color.r8, color.g8, color.b8)


func nearest_rgb(red: int, green: int, blue: int) -> int:
	var key: int = red << 16 | green << 8 | blue
	if _cache.has(key):
		return _cache[key]
	var found: int = nearest_lab(_lab_of(key))
	_cache[key] = found
	return found


func nearest_lab(lab: Vector3) -> int:
	var count: int = _labs.size()
	if count == 0:
		return 0
	# The first entry at least as light, then outwards both ways.
	var low: int = 0
	var high: int = count
	while low < high:
		var middle: int = (low + high) >> 1
		if _lightness[middle] < lab.x:
			low = middle + 1
		else:
			high = middle
	var best: int = -1
	var best_distance: float = INF
	var up: int = low
	var down: int = low - 1
	while up < count or down >= 0:
		if up < count:
			var gap: float = _lightness[up] - lab.x
			if gap * gap > best_distance:
				up = count
			else:
				var distance: float = lab.distance_squared_to(_labs[up])
				if distance < best_distance or (distance == best_distance and _indices[up] < best):
					best_distance = distance
					best = _indices[up]
				up += 1
		if down >= 0:
			var gap: float = lab.x - _lightness[down]
			if gap * gap > best_distance:
				down = -1
			else:
				var distance: float = lab.distance_squared_to(_labs[down])
				if distance < best_distance or (distance == best_distance and _indices[down] < best):
					best_distance = distance
					best = _indices[down]
				down -= 1
	return best


## The picture as indices (RG8, as layers store them).
func map(picture: Image, dithering: Dithering = Dithering.NONE) -> Image:
	var rgba: Image = picture
	if picture.get_format() != Image.FORMAT_RGBA8:
		rgba = picture.duplicate() as Image
		rgba.convert(Image.FORMAT_RGBA8)
	var size: Vector2i = rgba.get_size()
	var data: PackedByteArray = rgba.get_data()
	var out: PackedByteArray = PackedByteArray()
	out.resize(size.x * size.y * 2)
	match dithering:
		Dithering.FLOYD_STEINBERG:
			_diffuse(data, size, out)
		Dithering.ORDERED:
			for y: int in size.y:
				for x: int in size.x:
					var at: int = y * size.x + x
					if data[at * 4 + 3] < OPAQUE_FROM:
						continue
					var key: int = data[at * 4] << 16 | data[at * 4 + 1] << 8 | data[at * 4 + 2]
					out[at * 2] = plan(key)[Dither.BAYER_4[(y & 3) * 4 + (x & 3)]]
					out[at * 2 + 1] = IndexImage.OPAQUE
		_:
			for at: int in size.x * size.y:
				if data[at * 4 + 3] < OPAQUE_FROM:
					continue
				out[at * 2] = nearest_rgb(data[at * 4], data[at * 4 + 1], data[at * 4 + 2])
				out[at * 2 + 1] = IndexImage.OPAQUE
	return Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, out)


## The 16 entries that mix to the colour 0xRRGGBB, darkest first.
func plan(key: int) -> PackedByteArray:
	if _plans.has(key):
		return _plans[key]
	var target: Vector3 = _lab_of(key)
	var error: Vector3 = Vector3.ZERO
	var picks: Array[int] = []
	for step: int in PLAN_SIZE:
		var index: int = nearest_lab((target + error).clamp(LAB_LOW, LAB_HIGH))
		picks.append(index)
		error += target - _by_index[index]
	picks.sort_custom(func(a: int, b: int) -> bool:
		return _by_index[a].x < _by_index[b].x or (_by_index[a].x == _by_index[b].x and a < b))
	var result: PackedByteArray = PackedByteArray(picks)
	_plans[key] = result
	return result


func _lab_of(key: int) -> Vector3:
	if not _lab_cache.has(key):
		_lab_cache[key] = Oklab.from_color(Color8(key >> 16, key >> 8 & 0xFF, key & 0xFF))
	return _lab_cache[key]


func _diffuse(data: PackedByteArray, size: Vector2i, out: PackedByteArray) -> void:
	# Two rows of OKLab error, a pixel of margin each side.
	var width: int = size.x + 2
	var current: PackedVector3Array = PackedVector3Array()
	var below: PackedVector3Array = PackedVector3Array()
	current.resize(width)
	below.resize(width)
	for y: int in size.y:
		var forward: bool = y % 2 == 0
		var step: int = 1 if forward else -1
		for x: int in (range(size.x) if forward else range(size.x - 1, -1, -1)):
			var at: int = y * size.x + x
			if data[at * 4 + 3] < OPAQUE_FROM:
				continue
			var slot: int = x + 1
			var key: int = data[at * 4] << 16 | data[at * 4 + 1] << 8 | data[at * 4 + 2]
			var wanted: Vector3 = (_lab_of(key) + current[slot]).clamp(LAB_LOW, LAB_HIGH)
			var index: int = nearest_lab(wanted)
			out[at * 2] = index
			out[at * 2 + 1] = IndexImage.OPAQUE
			var error: Vector3 = wanted - _by_index[index]
			current[slot + step] += error * (7.0 / 16.0)
			below[slot - step] += error * (3.0 / 16.0)
			below[slot] += error * (5.0 / 16.0)
			below[slot + step] += error * (1.0 / 16.0)
		current = below
		below = PackedVector3Array()
		below.resize(width)
