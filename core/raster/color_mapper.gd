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
## Dithering adds and averages colours in linear light, where pixels seen
## together really mix (half black, half white looks like sRGB 188, not 128),
## and matches in OKLab; error kept in sRGB or OKLab makes mixes lighter than
## planned (L-08):
## - ORDERED: Knoll's pattern dithering. For each colour, 16 picks: each the
##   entry nearest to the colour plus the error the picks so far leave, so
##   together they average to it. Sorted by lightness, the Bayer 4 × 4 rank of the
##   pixel (anchored to the picture's corner) chooses among them. Works for any
##   palette, mixes hues as well as lightness, and a palette colour picks itself
##   16 times, so it stays.
## - FLOYD_STEINBERG: each pixel's error goes 7/16 right, 3/16 down left,
##   5/16 down, 1/16 down right, in serpentine order (rows alternate direction);
##   the colour it carries stays within 0 to 1, so error cannot pile up
##   on colours the palette cannot reach. Transparent pixels neither take nor pass
##   on error.
## - CHECKERBOARD: selective checkerboard, as pixel artists dither by hand. A
##   checkerboard of two entries reads as their 50 % mix, so between two entries
##   there are three looks: one, the mix, the other. Each colour takes its
##   nearest entry a, or a checkerboard of a and b (b the entry nearest to the
##   colour that averaged with a gives it) when: the colour is not already close
##   to a (SOLID_RANGE: flat areas stay flat), a and b are near each other
##   (MAX_SPAN: a mix of similar colours, not black and white), and their mix
##   is clearly closer than a (MIX_GAIN). Edges stay crisp: a pixel next to a
##   sharp change (EDGE_STEP) or a see-through pixel takes its nearest entry, so
##   silhouettes, outlines and text are not dithered. The darker entry goes where
##   x + y is even.

enum Dithering { NONE, ORDERED, FLOYD_STEINBERG, CHECKERBOARD }

const DITHERING_NAMES: PackedStringArray = ["None", "Ordered (Bayer 4×4)", "Floyd-Steinberg",
	"Checkerboard (selective)"]
## CHECKERBOARD: OKLab distance under which a colour is its nearest entry.
const SOLID_RANGE: float = 0.02
## CHECKERBOARD: the farthest apart (OKLab) two entries are mixed.
const MAX_SPAN: float = 0.25
## CHECKERBOARD: the mix must be this much closer than the nearest entry.
const MIX_GAIN: float = 0.7
## CHECKERBOARD: an OKLab step to a neighbour this big is an edge.
const EDGE_STEP: float = 0.12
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
## Linear light by palette index.
var _linear_by_index: PackedVector3Array = PackedVector3Array()
var _cache: Dictionary[int, int] = {}
var _lab_cache: Dictionary[int, Vector3] = {}
var _linear_cache: Dictionary[int, Vector3] = {}
## Knoll plans by colour: 16 indices, sorted by lightness.
var _plans: Dictionary[int, PackedByteArray] = {}
## Checkerboard picks by colour: (nearest, darker, lighter).
var _checks: Dictionary[int, Vector3i] = {}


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
		_linear_by_index.append(Oklab.linear_of(color))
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
		Dithering.CHECKERBOARD:
			var edges: PackedByteArray = edge_mask(data, size)
			for y: int in size.y:
				for x: int in size.x:
					var at: int = y * size.x + x
					if data[at * 4 + 3] < OPAQUE_FROM:
						continue
					var key: int = data[at * 4] << 16 | data[at * 4 + 1] << 8 | data[at * 4 + 2]
					out[at * 2] = checker_index(key, x, y, edges[at] != 0)
					out[at * 2 + 1] = IndexImage.OPAQUE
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


## CHECKERBOARD: the entry for colour 0xRRGGBB at (x, y); `edge` (from
## edge_mask()) keeps the nearest.
func checker_index(key: int, x: int, y: int, edge: bool) -> int:
	var pick: Vector3i = checker_pair(key)
	if edge:
		return pick.x
	return pick.y if (x + y) % 2 == 0 else pick.z


## CHECKERBOARD: for colour 0xRRGGBB, (nearest entry, darker, lighter); the
## same entry three times when the colour stays solid.
func checker_pair(key: int) -> Vector3i:
	if _checks.has(key):
		return _checks[key]
	var lab: Vector3 = _lab_of(key)
	var a: int = nearest_lab(lab)
	var result: Vector3i = Vector3i(a, a, a)
	if _by_index.size() > 1:
		var lab_a: Vector3 = _by_index[a]
		var off: float = lab.distance_to(lab_a)
		if off > SOLID_RANGE:
			var linear: Vector3 = _linear_of(key)
			var b: int = nearest_lab(Oklab.from_linear((linear * 2.0 - _linear_by_index[a]).clamp(Vector3.ZERO, Vector3.ONE)))
			var lab_b: Vector3 = _by_index[b]
			if b != a and lab_a.distance_to(lab_b) <= MAX_SPAN \
					and lab.distance_to(Oklab.from_linear((_linear_by_index[a] + _linear_by_index[b]) * 0.5)) < off * MIX_GAIN:
				var a_darker: bool = lab_a.x < lab_b.x or (lab_a.x == lab_b.x and a < b)
				result = Vector3i(a, a if a_darker else b, b if a_darker else a)
	_checks[key] = result
	return result


## CHECKERBOARD: 1 for each pixel of `data` (RGBA8, `size`) at an edge: a
## see-through pixel next to it, or a neighbour (4 around) at least EDGE_STEP
## away in OKLab. Clear pixels are not edges themselves.
func edge_mask(data: PackedByteArray, size: Vector2i) -> PackedByteArray:
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(size.x * size.y)
	var limit: float = EDGE_STEP * EDGE_STEP
	for y: int in size.y:
		for x: int in size.x:
			var at: int = y * size.x + x
			if data[at * 4 + 3] < OPAQUE_FROM:
				continue
			var lab: Vector3 = _lab_of(data[at * 4] << 16 | data[at * 4 + 1] << 8 | data[at * 4 + 2])
			for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + step.x
				var ny: int = y + step.y
				if nx < 0 or ny < 0 or nx >= size.x or ny >= size.y:
					continue
				var near: int = ny * size.x + nx
				if data[near * 4 + 3] < OPAQUE_FROM or lab.distance_squared_to(
						_lab_of(data[near * 4] << 16 | data[near * 4 + 1] << 8 | data[near * 4 + 2])) >= limit:
					mask[at] = 1
					break
	return mask


## The 16 entries that mix to the colour 0xRRGGBB, darkest first.
func plan(key: int) -> PackedByteArray:
	if _plans.has(key):
		return _plans[key]
	var target: Vector3 = _linear_of(key)
	var error: Vector3 = Vector3.ZERO
	var picks: Array[int] = []
	for step: int in PLAN_SIZE:
		var index: int = nearest_lab(Oklab.from_linear((target + error).clamp(Vector3.ZERO, Vector3.ONE)))
		picks.append(index)
		error += target - _linear_by_index[index]
	picks.sort_custom(func(a: int, b: int) -> bool:
		return _by_index[a].x < _by_index[b].x or (_by_index[a].x == _by_index[b].x and a < b))
	var result: PackedByteArray = PackedByteArray(picks)
	_plans[key] = result
	return result


func _linear_of(key: int) -> Vector3:
	if not _linear_cache.has(key):
		_linear_cache[key] = Oklab.linear_of(Color8(key >> 16, key >> 8 & 0xFF, key & 0xFF))
	return _linear_cache[key]


func _lab_of(key: int) -> Vector3:
	if not _lab_cache.has(key):
		_lab_cache[key] = Oklab.from_color(Color8(key >> 16, key >> 8 & 0xFF, key & 0xFF))
	return _lab_cache[key]


func _diffuse(data: PackedByteArray, size: Vector2i, out: PackedByteArray) -> void:
	# Two rows of linear-light error, a pixel of margin each side.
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
			var wanted: Vector3 = (_linear_of(key) + current[slot]).clamp(Vector3.ZERO, Vector3.ONE)
			var index: int = nearest_lab(Oklab.from_linear(wanted))
			out[at * 2] = index
			out[at * 2 + 1] = IndexImage.OPAQUE
			var error: Vector3 = wanted - _linear_by_index[index]
			current[slot + step] += error * (7.0 / 16.0)
			below[slot - step] += error * (3.0 / 16.0)
			below[slot] += error * (5.0 / 16.0)
			below[slot + step] += error * (1.0 / 16.0)
		current = below
		below = PackedVector3Array()
		below.resize(width)
