class_name PaletteOps
extends RefCounted
## Palette edits that move colours between entries, and the matching changes to
## the pixels that use them.
##
## An order is a list of old entry numbers, one per new position: order[3] = 7
## means the colour of entry 7 goes to entry 3. A remap table has 256 bytes: for
## each old index, the index pixels with it get instead.

enum SortKey { HUE, LUMINANCE }

## Colours closer than this in saturation count as greys when sorting by hue.
const GREY_SATURATION: float = 0.08


## The identity order for `count` entries.
static func identity(count: int) -> PackedInt32Array:
	var order: PackedInt32Array = PackedInt32Array()
	order.resize(count)
	for at: int in count:
		order[at] = at
	return order


## Entry `from` taken out and put back at `to`; the entries between shift by one.
static func moved(count: int, from: int, to: int) -> PackedInt32Array:
	var order: PackedInt32Array = identity(count)
	if from == to or from < 0 or to < 0 or from >= count or to >= count:
		return order
	order.remove_at(from)
	order.insert(to, from)
	return order


static func swapped(count: int, a: int, b: int) -> PackedInt32Array:
	var order: PackedInt32Array = identity(count)
	if a >= 0 and b >= 0 and a < count and b < count:
		order[a] = b
		order[b] = a
	return order


## Entries `first` to `last` (inclusive) sorted; the others keep their place.
## Hue sorting puts greys first, darkest first; colours follow by hue, then by
## lightness.
static func sorted(colors: PackedColorArray, first: int, last: int, key: SortKey) -> PackedInt32Array:
	var order: PackedInt32Array = identity(colors.size())
	var low: int = clampi(mini(first, last), 0, colors.size() - 1)
	var high: int = clampi(maxi(first, last), 0, colors.size() - 1)
	var run: Array[int] = []
	for at: int in range(low, high + 1):
		run.append(at)
	run.sort_custom(func(a: int, b: int) -> bool: return _comes_before(colors[a], colors[b], key, a, b))
	for at: int in run.size():
		order[low + at] = run[at]
	return order


## The colours in a new order.
static func reordered(colors: PackedColorArray, order: PackedInt32Array) -> PackedColorArray:
	var result: PackedColorArray = PackedColorArray()
	for old: int in order:
		result.append(colors[old])
	return result


## The remap table that makes pixels follow their colour to its new entry.
static func follow_table(order: PackedInt32Array) -> PackedByteArray:
	var table: PackedByteArray = identity_table()
	for at: int in order.size():
		table[order[at]] = at
	return table


static func identity_table() -> PackedByteArray:
	var table: PackedByteArray = PackedByteArray()
	table.resize(256)
	for at: int in 256:
		table[at] = at
	return table


static func is_identity(table: PackedByteArray) -> bool:
	for at: int in table.size():
		if table[at] != at:
			return false
	return true


## The picture with every opaque pixel's index passed through `table`, as a new
## picture. Transparent pixels stay as they are.
static func remapped(picture: Image, table: PackedByteArray) -> Image:
	var data: PackedByteArray = picture.get_data()
	for at: int in range(0, data.size(), 2):
		if data[at + 1] != IndexImage.TRANSPARENT:
			data[at] = table[data[at]]
	return Image.create_from_data(picture.get_width(), picture.get_height(), false, IndexImage.FORMAT, data)


## Which of the 256 indices the opaque pixels of these pictures use: 1 for used.
static func used_indices(pictures: Array[Image]) -> PackedByteArray:
	var used: PackedByteArray = PackedByteArray()
	used.resize(256)
	for picture: Image in pictures:
		var data: PackedByteArray = picture.get_data()
		for at: int in range(0, data.size(), 2):
			if data[at + 1] != IndexImage.TRANSPARENT:
				used[data[at]] = 1
	return used


## How many opaque pixels of these pictures use each of the 256 indices.
static func usage(pictures: Array[Image]) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(256)
	for picture: Image in pictures:
		var data: PackedByteArray = picture.get_data()
		for at: int in range(0, data.size(), 2):
			if data[at + 1] != IndexImage.TRANSPARENT:
				counts[data[at]] += 1
	return counts


## Reduce colours (L-04): which `remove` entries go so the picture changes least,
## and where their pixels go. One entry at a time, the one whose loss costs least:
## the pixels it moves (`counts`, from usage()) times the squared OKLab distance
## to the closest entry still kept, which then has those pixels too. Unused entries
## cost nothing, so they go first, the most alike first; a rarely used but distinct
## colour outlasts a common one that has a near twin. Entries marked in `kept` (1)
## stay, but others may merge into them. For each entry: itself when it stays,
## else the staying entry its pixels move to. Ties go to the later entry.
static func reduction(colors: PackedColorArray, remove: int, counts: PackedInt32Array,
		kept: PackedByteArray) -> PackedInt32Array:
	var size: int = colors.size()
	var labs: Array[Vector3] = []
	for color: Color in colors:
		labs.append(Oklab.from_color(color))
	var alive: PackedByteArray = PackedByteArray()
	alive.resize(size)
	alive.fill(1)
	var pixels: PackedInt32Array = PackedInt32Array()
	pixels.resize(size)
	for at: int in size:
		pixels[at] = counts[at] if at < counts.size() else 0
	var into: PackedInt32Array = identity(size)
	var nearest: PackedInt32Array = PackedInt32Array()
	nearest.resize(size)
	var distance: PackedFloat64Array = PackedFloat64Array()
	distance.resize(size)
	for at: int in size:
		_find_nearest(labs, alive, at, nearest, distance)
	for step: int in remove:
		var best: int = -1
		var best_cost: float = INF
		for at: int in size:
			if alive[at] == 0 or (at < kept.size() and kept[at] == 1) or nearest[at] < 0:
				continue
			var cost: float = pixels[at] * distance[at]
			if best < 0 or cost < best_cost or (cost == best_cost and distance[at] <= distance[best]):
				best = at
				best_cost = cost
		if best < 0:
			break
		var target: int = nearest[best]
		alive[best] = 0
		into[best] = target
		pixels[target] += pixels[best]
		for at: int in size:
			if alive[at] == 1 and nearest[at] == best:
				_find_nearest(labs, alive, at, nearest, distance)
	# Entries that merged into one that merged later follow it.
	for at: int in size:
		var final: int = into[at]
		while into[final] != final:
			final = into[final]
		into[at] = final
	return into


## The entries that stay after reduction(), in order.
static func kept_entries(into: PackedInt32Array) -> PackedInt32Array:
	var kept: PackedInt32Array = PackedInt32Array()
	for at: int in into.size():
		if into[at] == at:
			kept.append(at)
	return kept


## The remap table after reduction(): each entry to the new place of the entry it
## stays as, the staying entries closed up in order.
static func reduction_table(into: PackedInt32Array) -> PackedByteArray:
	var table: PackedByteArray = identity_table()
	var place: PackedInt32Array = PackedInt32Array()
	place.resize(into.size())
	var next: int = 0
	for at: int in into.size():
		if into[at] == at:
			place[at] = next
			next += 1
	for at: int in into.size():
		table[at] = place[into[at]]
	return table


static func _find_nearest(labs: Array[Vector3], alive: PackedByteArray, at: int, nearest: PackedInt32Array,
		distance: PackedFloat64Array) -> void:
	nearest[at] = -1
	distance[at] = INF
	for other: int in labs.size():
		if other == at or alive[other] == 0:
			continue
		var gap: float = labs[at].distance_squared_to(labs[other])
		if gap < distance[at]:
			distance[at] = gap
			nearest[at] = other


## The table sending every entry whose colour repeats an earlier entry to that
## earlier entry.
static func duplicates_table(colors: PackedColorArray) -> PackedByteArray:
	var table: PackedByteArray = identity_table()
	var first_of: Dictionary[Color, int] = {}
	for at: int in colors.size():
		if first_of.has(colors[at]):
			table[at] = first_of[colors[at]]
		else:
			first_of[colors[at]] = at
	return table


## The table for shrinking to `count` entries: pixels of removed entries move to
## the kept entry that looks closest.
static func shrink_table(colors: PackedColorArray, count: int) -> PackedByteArray:
	var table: PackedByteArray = identity_table()
	for at: int in range(count, colors.size()):
		table[at] = Oklab.nearest(colors[at], colors, count)
	return table


## Entries strictly between `first` and `last` become a gradient between their
## colours, blended in OKLab or in plain RGB.
static func gradient(colors: PackedColorArray, first: int, last: int, in_oklab: bool) -> PackedColorArray:
	var result: PackedColorArray = colors.duplicate()
	var low: int = mini(first, last)
	var high: int = maxi(first, last)
	if low < 0 or high >= colors.size() or high - low < 2:
		return result
	for at: int in range(low + 1, high):
		var weight: float = float(at - low) / (high - low)
		result[at] = Oklab.mix(colors[low], colors[high], weight) if in_oklab \
			else colors[low].lerp(colors[high], weight)
	return result


static func _comes_before(a: Color, b: Color, key: SortKey, a_at: int, b_at: int) -> bool:
	var a_light: float = Oklab.from_color(a).x
	var b_light: float = Oklab.from_color(b).x
	if key == SortKey.HUE:
		var a_grey: bool = a.s < GREY_SATURATION
		var b_grey: bool = b.s < GREY_SATURATION
		if a_grey != b_grey:
			return a_grey
		if not a_grey and not is_equal_approx(a.h, b.h):
			return a.h < b.h
	if not is_equal_approx(a_light, b_light):
		return a_light < b_light
	# Equal colours keep their order.
	return a_at < b_at
