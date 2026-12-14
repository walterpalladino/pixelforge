class_name Quantizer
extends RefCounted
## Picks a palette for a truecolour picture.
##
## A picture with no more colours than asked for gives exactly those colours.
## Otherwise median cut runs in OKLab, so boxes split where the eye sees the
## biggest difference: colours are first gathered into 5-bit-per-channel bins
## (each bin keeps the average of its real colours, weighted by pixel count),
## then the box with the widest spread times its weight is split at its weighted
## median, until there are enough boxes. Each box gives its weighted average.
##
## Pixels under half opacity are left out. Results are sorted dark to light.
## (M5-14 adds keeping locked entries.)

const OPAQUE_ENOUGH: int = 128


## Up to `count` colours (2–256) for the picture; empty when it has no opaque pixel.
static func palette_for(picture: Image, count: int) -> PackedColorArray:
	var wanted: int = clampi(count, Palette.MIN_SIZE, Palette.MAX_SIZE)
	var exact: PackedColorArray = unique_colors(picture, wanted)
	if not exact.is_empty():
		return _by_lightness(exact)
	return _by_lightness(median_cut(picture, wanted))


## Every opaque colour in the picture, in the order first met; empty when there
## are more than `limit`.
static func unique_colors(picture: Image, limit: int) -> PackedColorArray:
	var rgba: PackedByteArray = _rgba_bytes(picture)
	var seen: Dictionary[int, bool] = {}
	var colors: PackedColorArray = PackedColorArray()
	for at: int in range(0, rgba.size(), 4):
		if rgba[at + 3] < OPAQUE_ENOUGH:
			continue
		var key: int = (rgba[at] << 16) | (rgba[at + 1] << 8) | rgba[at + 2]
		if not seen.has(key):
			if seen.size() == limit:
				return PackedColorArray()
			seen[key] = true
			colors.append(Color8(rgba[at], rgba[at + 1], rgba[at + 2]))
	return colors


## `count` colours chosen by median cut (fewer when the picture has fewer bins).
static func median_cut(picture: Image, count: int) -> PackedColorArray:
	var bins: Array[Bin] = _bins(picture)
	if bins.is_empty():
		return PackedColorArray()
	var boxes: Array[Box] = [Box.new(bins)]
	while boxes.size() < count:
		var widest: int = -1
		var best_score: float = 0.0
		for at: int in boxes.size():
			var score: float = boxes[at].score()
			if boxes[at].bins.size() > 1 and score > best_score:
				best_score = score
				widest = at
		if widest < 0:
			break
		var halves: Array[Box] = boxes[widest].split()
		boxes[widest] = halves[0]
		boxes.append(halves[1])
	var colors: PackedColorArray = PackedColorArray()
	for box: Box in boxes:
		colors.append(Palette.snap(Oklab.to_color(box.average()), Palette.DEFAULT_BIT_DEPTH))
	return colors


## The pixels of a set of nearby colours, kept in OKLab.
class Bin:
	extends RefCounted
	var lab: Vector3
	var weight: int

	func _init(bin_lab: Vector3, bin_weight: int) -> void:
		lab = bin_lab
		weight = bin_weight


class Box:
	extends RefCounted
	var bins: Array[Bin]
	var weight: int = 0
	var low: Vector3 = Vector3.INF
	var high: Vector3 = -Vector3.INF

	func _init(box_bins: Array[Bin]) -> void:
		bins = box_bins
		for item: Bin in bins:
			weight += item.weight
			low = low.min(item.lab)
			high = high.max(item.lab)

	## Wider and busier boxes split first.
	func score() -> float:
		var spread: Vector3 = high - low
		return maxf(spread.x, maxf(spread.y, spread.z)) * sqrt(float(weight))

	func average() -> Vector3:
		var total: Vector3 = Vector3.ZERO
		for item: Bin in bins:
			total += item.lab * item.weight
		return total / float(weight)

	## Two boxes, cut across the widest axis at the weighted median.
	func split() -> Array[Box]:
		var spread: Vector3 = high - low
		var axis: int = spread.max_axis_index()
		var ordered: Array[Bin] = bins.duplicate()
		ordered.sort_custom(func(a: Bin, b: Bin) -> bool: return a.lab[axis] < b.lab[axis])
		var half: int = weight >> 1
		var running: int = 0
		var cut: int = 1
		for at: int in ordered.size() - 1:
			running += ordered[at].weight
			cut = at + 1
			if running >= half:
				break
		return [Box.new(ordered.slice(0, cut)), Box.new(ordered.slice(cut))]


static func _bins(picture: Image) -> Array[Bin]:
	var rgba: PackedByteArray = _rgba_bytes(picture)
	# Per 15-bit key: summed red, green, blue and pixel count.
	var sums: Dictionary[int, Vector4i] = {}
	for at: int in range(0, rgba.size(), 4):
		if rgba[at + 3] < OPAQUE_ENOUGH:
			continue
		var key: int = ((rgba[at] >> 3) << 10) | ((rgba[at + 1] >> 3) << 5) | (rgba[at + 2] >> 3)
		var pixel: Vector4i = Vector4i(rgba[at], rgba[at + 1], rgba[at + 2], 1)
		if sums.has(key):
			sums[key] += pixel
		else:
			sums[key] = pixel
	var bins: Array[Bin] = []
	for key: int in sums:
		var sum: Vector4i = sums[key]
		var color: Color = Color8(roundi(float(sum.x) / sum.w), roundi(float(sum.y) / sum.w), roundi(float(sum.z) / sum.w))
		bins.append(Bin.new(Oklab.from_color(color), sum.w))
	return bins


static func _by_lightness(colors: PackedColorArray) -> PackedColorArray:
	var list: Array[Color] = []
	for color: Color in colors:
		list.append(color)
	list.sort_custom(func(a: Color, b: Color) -> bool: return Oklab.from_color(a).x < Oklab.from_color(b).x)
	return PackedColorArray(list)


static func _rgba_bytes(picture: Image) -> PackedByteArray:
	var copy: Image = picture
	if picture.get_format() != Image.FORMAT_RGBA8:
		copy = picture.duplicate() as Image
		copy.convert(Image.FORMAT_RGBA8)
	return copy.get_data()
