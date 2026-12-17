class_name CellColorsRule
extends TargetRule
## At most `max_colors` different indices in each cell of the picture: 2 in each
## 8×8 cell for the ZX Spectrum (ink and paper) and C64 hires, 3 in each 4×8 cell
## for C64 multicolour, whose shared background colour is free (`background_free`).
## Cells start at the picture's top left corner. Machines with more to say about a
## cell (the Spectrum's shared BRIGHT bit) extend this and override cell_problem().

## How many combinations conversion tries per cell before choosing one entry at a
## time instead (16 entries, 3 colours: 560).
const COMBINATION_LIMIT: int = 600

var cell: Vector2i
var max_colors: int
## Whether the document's background index is free in every cell (it does not
## count towards max_colors).
var background_free: bool


func _init(cell_size: Vector2i, colors: int, free_background: bool = false,
		rule_name: String = "Colours per cell") -> void:
	cell = Vector2i(maxi(1, cell_size.x), maxi(1, cell_size.y))
	max_colors = maxi(1, colors)
	background_free = free_background
	name = rule_name


## The area grown to whole cells.
func places(area: Rect2i, picture_size: Vector2i) -> Rect2i:
	var clipped: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, picture_size))
	if clipped.size == Vector2i.ZERO:
		return clipped
	var start: Vector2i = clipped.position - Vector2i(clipped.position.x % cell.x, clipped.position.y % cell.y)
	var end: Vector2i = Vector2i(ceili(float(clipped.end.x) / cell.x) * cell.x, ceili(float(clipped.end.y) / cell.y) * cell.y)
	return Rect2i(start, end - start).intersection(Rect2i(Vector2i.ZERO, picture_size))


func check(picture: Image, background: int, area: Rect2i) -> Array[TargetClash]:
	var clashes: Array[TargetClash] = []
	var whole: Rect2i = places(area, picture.get_size())
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var problem: String = cell_problem(cell_indices(data, width, place, background), background)
			if not problem.is_empty():
				clashes.append(TargetClash.new(place, problem))
	return clashes


## Conversion: each cell takes the `max_colors` entries (plus a free background)
## that match its full-colour pixels best, the smallest sum of OKLab differences
## over its pixels, and each pixel the nearest of them. Every combination is tried
## within each of candidate_sets(); past COMBINATION_LIMIT combinations, entries
## are added one at a time, the most helpful first.
func convert(rgb: Image, colors: PackedColorArray, usable: int, background: int, into: Image) -> void:
	var size: Vector2i = rgb.get_size()
	var data: PackedByteArray = rgb.get_data()
	var out: PackedByteArray = into.get_data()
	var labs: Array[Vector3] = []
	for index: int in usable:
		labs.append(Oklab.from_color(colors[index]))
	var sets: Array[PackedByteArray] = candidate_sets(usable)
	var free: int = background if background_free and background < usable else -1
	var lab_of: Dictionary[int, Vector3] = {}
	for top: int in range(0, size.y, cell.y):
		for left: int in range(0, size.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(Rect2i(Vector2i.ZERO, size))
			# The cell's colours and how many pixels show each.
			var weights: Dictionary[int, int] = {}
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					var at: int = (y * size.x + x) * 4
					var key: int = (data[at] << 16) | (data[at + 1] << 8) | data[at + 2]
					weights[key] = weights.get(key, 0) + 1
			var keys: Array[int] = []
			keys.assign(weights.keys())
			var counts: PackedInt32Array = PackedInt32Array()
			# Squared distances, one row of `usable` per colour.
			var distances: PackedFloat32Array = PackedFloat32Array()
			distances.resize(keys.size() * usable)
			for row: int in keys.size():
				var key: int = keys[row]
				counts.append(weights[key])
				if not lab_of.has(key):
					lab_of[key] = Oklab.from_color(Color8(key >> 16, (key >> 8) & 255, key & 255))
				for index: int in usable:
					distances[row * usable + index] = lab_of[key].distance_squared_to(labs[index])
			var chosen: PackedByteArray = best_colors(distances, counts, usable, sets, free)
			if free >= 0 and not chosen.has(free):
				chosen.append(free)
			var picked: Dictionary[int, int] = {}
			for row: int in keys.size():
				var best: int = chosen[0]
				for index: int in chosen:
					if distances[row * usable + index] < distances[row * usable + best]:
						best = index
				picked[keys[row]] = best
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					var at: int = (y * size.x + x) * 4
					var key: int = (data[at] << 16) | (data[at + 1] << 8) | data[at + 2]
					out[(y * size.x + x) * 2] = picked[key]
					out[(y * size.x + x) * 2 + 1] = IndexImage.OPAQUE
	into.set_data(size.x, size.y, false, IndexImage.FORMAT, out)


## The groups of entries a cell chooses its colours within: all usable entries
## here; the ZX Spectrum's halves (one BRIGHT bit per cell).
func candidate_sets(usable: int) -> Array[PackedByteArray]:
	var all: PackedByteArray = PackedByteArray()
	for index: int in usable:
		all.append(index)
	return [all]


## The entries a cell keeps: within one of `sets`, the up to `max_colors` that
## give the smallest total difference. `distances` has a row of `usable` squared
## distances per colour of the cell and `counts` its pixels; `free` (or -1) is an
## entry the cell has anyway.
func best_colors(distances: PackedFloat32Array, counts: PackedInt32Array, usable: int,
		sets: Array[PackedByteArray], free: int) -> PackedByteArray:
	var best: PackedByteArray = PackedByteArray()
	var best_cost: float = INF
	for entries: PackedByteArray in sets:
		var take: int = mini(max_colors, entries.size())
		if take == 0:
			continue
		var tried: PackedByteArray = PackedByteArray()
		var cost: float = INF
		if _combinations(entries.size(), take) <= COMBINATION_LIMIT:
			var picks: PackedInt32Array = PackedInt32Array()
			for at: int in take:
				picks.append(at)
			while true:
				var choice: PackedByteArray = PackedByteArray()
				for at: int in picks:
					choice.append(entries[at])
				var choice_cost: float = _cost(distances, counts, usable, choice, free, cost)
				if choice_cost < cost:
					cost = choice_cost
					tried = choice
				# The next combination, in order.
				var moved: int = take - 1
				while moved >= 0 and picks[moved] == entries.size() - take + moved:
					moved -= 1
				if moved < 0:
					break
				picks[moved] += 1
				for after: int in range(moved + 1, take):
					picks[after] = picks[after - 1] + 1
		else:
			for _round: int in take:
				var pick: int = -1
				var pick_cost: float = INF
				for index: int in entries:
					if tried.has(index):
						continue
					var trial: PackedByteArray = tried.duplicate()
					trial.append(index)
					var trial_cost: float = _cost(distances, counts, usable, trial, free, pick_cost)
					if trial_cost < pick_cost:
						pick_cost = trial_cost
						pick = index
				tried.append(pick)
				cost = pick_cost
		if cost < best_cost:
			best_cost = cost
			best = tried
	return best


## The total difference with `choice` (and `free`), or a number at least `limit`
## as soon as it reaches it.
static func _cost(distances: PackedFloat32Array, counts: PackedInt32Array, usable: int,
		choice: PackedByteArray, free: int, limit: float) -> float:
	var total: float = 0.0
	for row: int in counts.size():
		var nearest: float = distances[row * usable + free] if free >= 0 else INF
		for index: int in choice:
			nearest = minf(nearest, distances[row * usable + index])
		total += nearest * counts[row]
		if total >= limit:
			return total
	return total


static func _combinations(count: int, take: int) -> int:
	var result: int = 1
	for at: int in take:
		result = roundi(float(result) * (count - at) / (at + 1))
	return result


## Each broken cell keeps the colours most of its pixels show (the background
## too, when it is free) and the other pixels take the nearest kept colour. Ties
## keep the lower index. Machines that override cell_problem() may need to
## override this too.
func fix(picture: Image, colors: PackedColorArray, background: int, area: Rect2i) -> int:
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var fixed: int = 0
	for clash: TargetClash in check(picture, background, area):
		var place: Rect2i = clash.rect
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(256)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				counts[TargetRule.index_at(data, width, x, y, background)] += 1
		var kept: PackedByteArray = kept_colors(counts, background)
		var moved_to: PackedInt32Array = PackedInt32Array()
		moved_to.resize(256)
		moved_to.fill(-1)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				var index: int = TargetRule.index_at(data, width, x, y, background)
				if kept.has(index):
					continue
				if moved_to[index] < 0:
					moved_to[index] = TargetRule.nearest_allowed(index, kept, colors)
				var at: int = (y * width + x) * 2
				data[at] = moved_to[index]
				data[at + 1] = IndexImage.OPAQUE
		fixed += 1
	if fixed > 0:
		picture.set_data(width, picture.get_height(), false, IndexImage.FORMAT, data)
	return fixed


## The colours a cell keeps, given how many of its pixels show each index: the
## most used, as many as allowed, plus the background when it is free.
func kept_colors(counts: PackedInt32Array, background: int) -> PackedByteArray:
	var used: Array[int] = []
	for index: int in counts.size():
		if counts[index] > 0 and not (background_free and index == background):
			used.append(index)
	used.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var kept: PackedByteArray = PackedByteArray()
	for index: int in used.slice(0, max_colors):
		kept.append(index)
	if background_free:
		kept.append(background)
	return kept


## Keeps each cell's colours counted through the stroke (see CellJudge).
func judge(shown: Callable, picture_size: Vector2i, background: int) -> RuleJudge:
	return CellJudge.new(self, shown, picture_size, background)


## What is wrong in a cell that shows `indices` (each once, in the order first
## seen), or an empty string.
func cell_problem(indices: PackedByteArray, background: int) -> String:
	var counted: int = indices.size()
	if background_free and indices.has(background):
		counted -= 1
	if counted <= max_colors:
		return ""
	# Short: the status bar shows it beside the pointer's pixel and colour.
	var free_note: String = " besides the background" if background_free else ""
	return "Cell: %d colours%s, %d allowed." % [counted, free_note, max_colors]


## The different indices a cell shows, each once, in the order first seen.
static func cell_indices(data: PackedByteArray, width: int, place: Rect2i, background: int) -> PackedByteArray:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(256)
	var found: PackedByteArray = PackedByteArray()
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = TargetRule.index_at(data, width, x, y, background)
			if seen[index] == 0:
				seen[index] = 1
				found.append(index)
	return found


## Strict mode's judge: counts each cell's colours once, when first asked about,
## then keeps the counts up to date, so a fill costs little per pixel. Asks
## cell_problem() whenever the set of colours would change, so machines that
## override it are judged by their own rules.
class CellJudge extends RuleJudge:
	var _cells: Dictionary[Vector2i, Counted] = {}

	func refusal(pixel: Vector2i, index: int) -> String:
		var rule: CellColorsRule = _rule as CellColorsRule
		var counted: Counted = _counted(pixel)
		if counted.broken:
			return ""
		var old: int = _shown.call(pixel.x, pixel.y)
		var drops: bool = old != index and counted.counts[old] == 1
		var adds: bool = counted.counts[index] == 0
		if not drops and not adds:
			return ""
		return rule.cell_problem(counted.after(old, index, drops, adds), _background)

	func wrote(pixel: Vector2i, old: int, index: int) -> void:
		var origin: Vector2i = _origin(pixel)
		if not _cells.has(origin):
			return
		var counted: Counted = _cells[origin]
		var drops: bool = old != index and counted.counts[old] == 1
		var adds: bool = counted.counts[index] == 0
		counted.counts[old] -= 1
		counted.counts[index] += 1
		if drops or adds:
			counted.indices = counted.after(old, index, drops, adds)
			counted.broken = not (_rule as CellColorsRule).cell_problem(counted.indices, _background).is_empty()

	func forget() -> void:
		_cells.clear()

	func _origin(pixel: Vector2i) -> Vector2i:
		var cell: Vector2i = (_rule as CellColorsRule).cell
		return pixel - Vector2i(pixel.x % cell.x, pixel.y % cell.y)

	func _counted(pixel: Vector2i) -> Counted:
		var origin: Vector2i = _origin(pixel)
		if _cells.has(origin):
			return _cells[origin]
		var counted: Counted = Counted.new()
		var place: Rect2i = _rule.places(Rect2i(pixel, Vector2i.ONE), _size)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				var shown_index: int = _shown.call(x, y)
				if counted.counts[shown_index] == 0:
					counted.indices.append(shown_index)
				counted.counts[shown_index] += 1
		counted.broken = not (_rule as CellColorsRule).cell_problem(counted.indices, _background).is_empty()
		_cells[origin] = counted
		return counted


## One cell's colours: how many pixels show each index, and the indices shown.
class Counted:
	var counts: PackedInt32Array = PackedInt32Array()
	var indices: PackedByteArray = PackedByteArray()
	var broken: bool = false

	func _init() -> void:
		counts.resize(256)

	## The indices shown once a pixel goes from `old` to `index`.
	func after(old: int, index: int, drops: bool, adds: bool) -> PackedByteArray:
		var changed: PackedByteArray = indices.duplicate()
		if drops:
			changed.remove_at(changed.find(old))
		if adds:
			changed.append(index)
		return changed
