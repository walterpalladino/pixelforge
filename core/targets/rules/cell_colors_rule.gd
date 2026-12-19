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
## How much a mix of two far colours costs over a mix of two near ones (see
## convert()): the dithered pixels' spread, in OKLab squared.
const MIX_NOISE: float = 0.25
## How many of a cell's best colour choices Ordered and Checkerboard dithering
## try; the one that looks closest when blurred is kept (see convert()).
const DITHER_TRIES: int = 4
## The blur a dithered cell is judged by: binomial 3×3.
const CELL_BLUR: PackedFloat32Array = [0.25, 0.5, 0.25]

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


func check(picture: Image, background: int, area: Rect2i,
		_colors: PackedColorArray = PackedColorArray()) -> Array[TargetClash]:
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
## over its pixels. Every combination is tried within each of candidate_sets();
## past COMBINATION_LIMIT combinations, entries are added one at a time, the most
## helpful first. Then each pixel takes one of its cell's entries:
## - without `dithering`, the nearest;
## - ORDERED: Knoll's pattern (as ColorMapper) over the cell's entries, by the
##   pixel's Bayer 4×4 rank, so mixes of ink and paper stand for the colours
##   between them;
## - FLOYD_STEINBERG: error spread over the whole picture (as ColorMapper),
##   each pixel the nearest of its own cell's entries;
## - CHECKERBOARD: ColorMapper's selective checkerboard over the cell's entries
##   (edges found in the whole picture stay solid).
## With dithering, entries are chosen for the colours their mixes make too: a
## colour costs its distance to the nearest mix of two entries, plus MIX_NOISE
## times how far apart they are (a grey from black and white is noisier than from
## two greys). ORDERED and CHECKERBOARD then dither the cell with each of its
## DITHER_TRIES best choices and keep the one whose result, blurred, is closest
## to the cell blurred: the mix cost only guesses how a pattern will look, and
## neighbouring cells guessing differently showed as blocks in gradients.
func convert(rgb: Image, colors: PackedColorArray, usable: int, background: int, into: Image,
		dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE) -> void:
	var size: Vector2i = rgb.get_size()
	var data: PackedByteArray = rgb.get_data()
	var out: PackedByteArray = into.get_data()
	var labs: Array[Vector3] = []
	var linears: Array[Vector3] = []
	for index: int in usable:
		labs.append(Oklab.from_color(colors[index]))
		linears.append(Oklab.linear_of(colors[index]))
	var sets: Array[PackedByteArray] = candidate_sets(usable)
	var free: int = background if background_free and background < usable else -1
	var lab_of: Dictionary[int, Vector3] = {}
	var linear_of: Dictionary[int, Vector3] = {}
	var mixing: bool = dithering != ColorMapper.Dithering.NONE
	var mappers: Dictionary[String, ColorMapper] = {}
	var checker: bool = dithering == ColorMapper.Dithering.CHECKERBOARD
	var edges: PackedByteArray = ColorMapper.new(colors, usable).edge_mask(data, size) if checker else PackedByteArray()
	var columns: int = ceili(float(size.x) / cell.x)
	var allowed: Array[PackedByteArray] = []
	allowed.resize(columns * ceili(float(size.y) / cell.y))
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
			var mixes: PackedFloat32Array = PackedFloat32Array()
			if mixing:
				mixes = _mix_costs(keys, lab_of, labs, linears, usable, sets, free)
			var diffusing: bool = dithering == ColorMapper.Dithering.FLOYD_STEINBERG
			# Floyd-Steinberg judges its choices by the ordered pattern: the error it
			# spreads is not known yet, but mixes the pattern makes it can make too.
			var patterned: bool = dithering == ColorMapper.Dithering.ORDERED or checker or diffusing
			var choices: Array[PackedByteArray] = best_choices(distances, counts, usable, sets, free, mixes,
				DITHER_TRIES if patterned else 1)
			for chosen: PackedByteArray in choices:
				if free >= 0 and not chosen.has(free):
					chosen.append(free)
				chosen.sort()
			var cell_at: int = floori(float(top) / cell.y) * columns + floori(float(left) / cell.x)
			if choices.size() == 1 and diffusing:
				allowed[cell_at] = choices[0]
				continue
			var rows: Dictionary[int, int] = {}
			for row: int in keys.size():
				rows[keys[row]] = row
			var best_pixels: PackedByteArray = PackedByteArray()
			var best_choice: PackedByteArray = choices[0]
			var best_score: float = INF
			var wanted: PackedVector3Array = PackedVector3Array()
			if choices.size() > 1:
				wanted = _blurred_source(place, data, size, linear_of)
			for chosen: PackedByteArray in choices:
				var mapper: ColorMapper = null
				if patterned:
					var name_of: String = chosen.hex_encode()
					if not mappers.has(name_of):
						var chosen_colors: PackedColorArray = PackedColorArray()
						for index: int in chosen:
							chosen_colors.append(colors[index])
						mappers[name_of] = ColorMapper.new(chosen_colors)
					mapper = mappers[name_of]
				var pixels: PackedByteArray = _dithered_cell(place, data, size, chosen, rows, distances, usable,
					mapper, checker, edges)
				if choices.size() == 1:
					best_pixels = pixels
					break
				var score: float = _cell_error(place.size, wanted, pixels, linears)
				if score < best_score:
					best_score = score
					best_pixels = pixels
					best_choice = chosen
			if diffusing:
				allowed[cell_at] = best_choice
				continue
			var at_pixel: int = 0
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					out[(y * size.x + x) * 2] = best_pixels[at_pixel]
					out[(y * size.x + x) * 2 + 1] = IndexImage.OPAQUE
					at_pixel += 1
	if dithering == ColorMapper.Dithering.FLOYD_STEINBERG:
		_diffuse(data, size, labs, linears, allowed, columns, out)
	into.set_data(size.x, size.y, false, IndexImage.FORMAT, out)


## The cell's pixels (row by row) as entries of `chosen`: the nearest, or
## `mapper`'s Knoll pattern, or its selective checkerboard when `checker`.
## `rows` gives each colour's row in `distances`.
func _dithered_cell(place: Rect2i, data: PackedByteArray, size: Vector2i, chosen: PackedByteArray,
		rows: Dictionary[int, int], distances: PackedFloat32Array, usable: int, mapper: ColorMapper, checker: bool,
		edges: PackedByteArray) -> PackedByteArray:
	var picked: Dictionary[int, int] = {}
	for key: int in rows:
		var row: int = rows[key]
		var best: int = chosen[0]
		for index: int in chosen:
			if distances[row * usable + index] < distances[row * usable + best]:
				best = index
		picked[key] = best
	var pixels: PackedByteArray = PackedByteArray()
	pixels.resize(place.size.x * place.size.y)
	var at_pixel: int = 0
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var at: int = (y * size.x + x) * 4
			var key: int = (data[at] << 16) | (data[at + 1] << 8) | data[at + 2]
			var index: int = picked[key]
			if checker:
				index = chosen[mapper.checker_index(key, x, y, edges[y * size.x + x] != 0)]
			elif mapper != null:
				index = chosen[mapper.plan(key)[Dither.BAYER_4[(y & 3) * 4 + (x & 3)]]]
			pixels[at_pixel] = index
			at_pixel += 1
	return pixels


## The picture in `place` as the eye sees it: blurred (CELL_BLUR, within the
## cell) in linear light, as OKLab, row by row. `linear_of` caches colours.
static func _blurred_source(place: Rect2i, data: PackedByteArray, size: Vector2i,
		linear_of: Dictionary[int, Vector3]) -> PackedVector3Array:
	var values: PackedVector3Array = PackedVector3Array()
	values.resize(place.size.x * place.size.y)
	for y: int in place.size.y:
		for x: int in place.size.x:
			var at: int = ((place.position.y + y) * size.x + place.position.x + x) * 4
			var key: int = (data[at] << 16) | (data[at + 1] << 8) | data[at + 2]
			if not linear_of.has(key):
				linear_of[key] = Oklab.linear_of(Color8(data[at], data[at + 1], data[at + 2]))
			values[y * place.size.x + x] = linear_of[key]
	var blurred: PackedVector3Array = _blurred_cell(values, place.size.x, place.size.y)
	for at: int in blurred.size():
		blurred[at] = Oklab.from_linear(blurred[at])
	return blurred


## How far a dithered cell (`pixels`, row by row) looks from the picture there
## (`wanted`, from _blurred_source()): the sum of OKLab distances, the cell
## blurred the same way.
static func _cell_error(cell_size: Vector2i, wanted: PackedVector3Array, pixels: PackedByteArray,
		linears: Array[Vector3]) -> float:
	var shown: PackedVector3Array = PackedVector3Array()
	shown.resize(pixels.size())
	for at: int in pixels.size():
		shown[at] = linears[pixels[at]]
	var blurred: PackedVector3Array = _blurred_cell(shown, cell_size.x, cell_size.y)
	var total: float = 0.0
	for at: int in blurred.size():
		total += wanted[at].distance_to(Oklab.from_linear(blurred[at]))
	return total


static func _blurred_cell(values: PackedVector3Array, width: int, height: int) -> PackedVector3Array:
	var across: PackedVector3Array = PackedVector3Array()
	across.resize(values.size())
	for y: int in height:
		for x: int in width:
			across[y * width + x] = values[y * width + maxi(0, x - 1)] * CELL_BLUR[0] \
				+ values[y * width + x] * CELL_BLUR[1] + values[y * width + mini(width - 1, x + 1)] * CELL_BLUR[2]
	var result: PackedVector3Array = PackedVector3Array()
	result.resize(values.size())
	for y: int in height:
		for x: int in width:
			result[y * width + x] = across[maxi(0, y - 1) * width + x] * CELL_BLUR[0] \
				+ across[y * width + x] * CELL_BLUR[1] + across[mini(height - 1, y + 1) * width + x] * CELL_BLUR[2]
	return result


## For each colour of the cell (`keys`) and each two entries of one set (or with
## the free one), the cost of standing for the colour by mixing them: a row of
## `usable` × `usable` per colour, the lower entry first; INF elsewhere. The mix
## is made in linear light (`linears`, as the eye blends pixels), the share the
## one that comes closest there, and judged in OKLab.
func _mix_costs(keys: Array[int], lab_of: Dictionary[int, Vector3], labs: Array[Vector3],
		linears: Array[Vector3], usable: int, sets: Array[PackedByteArray], free: int) -> PackedFloat32Array:
	var square: int = usable * usable
	var mixes: PackedFloat32Array = PackedFloat32Array()
	mixes.resize(keys.size() * square)
	mixes.fill(INF)
	var linear_of: Array[Vector3] = []
	for key: int in keys:
		linear_of.append(Oklab.linear_of(Color8(key >> 16, (key >> 8) & 255, key & 255)))
	var done: Dictionary[int, bool] = {}
	for entries: PackedByteArray in sets:
		var members: PackedByteArray = entries.duplicate()
		if free >= 0 and not members.has(free):
			members.append(free)
		for first: int in members.size():
			for second: int in range(first + 1, members.size()):
				var a: int = mini(members[first], members[second])
				var b: int = maxi(members[first], members[second])
				if done.has(a * usable + b):
					continue
				done[a * usable + b] = true
				var span: Vector3 = linears[b] - linears[a]
				var length: float = span.length_squared()
				var spread: float = labs[a].distance_squared_to(labs[b])
				for row: int in keys.size():
					var lab: Vector3 = lab_of[keys[row]]
					var share: float = 0.0 if length == 0.0 \
						else clampf((linear_of[row] - linears[a]).dot(span) / length, 0.0, 1.0)
					var mixed: Vector3 = Oklab.from_linear(linears[a] + span * share)
					mixes[row * square + a * usable + b] = lab.distance_squared_to(mixed) \
						+ MIX_NOISE * share * (1.0 - share) * spread
	return mixes


## Floyd-Steinberg over the whole picture in linear light, as ColorMapper does it, each
## pixel the nearest of its cell's entries (`allowed`, by cell). A pixel aims no
## further than its cell's colours reach (each channel between their lowest and
## highest): error a cell cannot show is dropped, not passed on to pile up in the
## next cells (a red ball or a magenta sky where a cell lacked a colour).
func _diffuse(data: PackedByteArray, size: Vector2i, labs: Array[Vector3], linears: Array[Vector3],
		allowed: Array[PackedByteArray], columns: int, out: PackedByteArray) -> void:
	var linear_of: Dictionary[int, Vector3] = {}
	var lows: PackedVector3Array = PackedVector3Array()
	var highs: PackedVector3Array = PackedVector3Array()
	for entries: PackedByteArray in allowed:
		var low: Vector3 = Vector3.ONE
		var high: Vector3 = Vector3.ZERO
		for entry: int in entries:
			low = low.min(linears[entry])
			high = high.max(linears[entry])
		lows.append(low)
		highs.append(high)
	var width: int = size.x + 2
	var current: PackedVector3Array = PackedVector3Array()
	var below: PackedVector3Array = PackedVector3Array()
	current.resize(width)
	below.resize(width)
	for y: int in size.y:
		var forward: bool = y % 2 == 0
		var step: int = 1 if forward else -1
		var row: int = floori(float(y) / cell.y) * columns
		for x: int in (range(size.x) if forward else range(size.x - 1, -1, -1)):
			var at: int = y * size.x + x
			var slot: int = x + 1
			var key: int = (data[at * 4] << 16) | (data[at * 4 + 1] << 8) | data[at * 4 + 2]
			if not linear_of.has(key):
				linear_of[key] = Oklab.linear_of(Color8(key >> 16, (key >> 8) & 255, key & 255))
			var cell_at: int = row + floori(float(x) / cell.x)
			var wanted: Vector3 = (linear_of[key] + current[slot]).clamp(lows[cell_at], highs[cell_at])
			var wanted_lab: Vector3 = Oklab.from_linear(wanted)
			var entries: PackedByteArray = allowed[cell_at]
			var index: int = entries[0]
			for entry: int in entries:
				if wanted_lab.distance_squared_to(labs[entry]) < wanted_lab.distance_squared_to(labs[index]):
					index = entry
			out[at * 2] = index
			out[at * 2 + 1] = IndexImage.OPAQUE
			var error: Vector3 = wanted - linears[index]
			current[slot + step] += error * (7.0 / 16.0)
			below[slot - step] += error * (3.0 / 16.0)
			below[slot] += error * (5.0 / 16.0)
			below[slot + step] += error * (1.0 / 16.0)
		current = below
		below = PackedVector3Array()
		below.resize(width)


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
## entry the cell has anyway. With `mixes` (see _mix_costs()), a colour may also
## be stood for by mixing two of the entries.
func best_colors(distances: PackedFloat32Array, counts: PackedInt32Array, usable: int,
		sets: Array[PackedByteArray], free: int, mixes: PackedFloat32Array = PackedFloat32Array()) -> PackedByteArray:
	return best_choices(distances, counts, usable, sets, free, mixes, 1)[0]


## As best_colors(), the `keep` best choices, best first (fewer when there are
## fewer combinations; past COMBINATION_LIMIT, one per set).
func best_choices(distances: PackedFloat32Array, counts: PackedInt32Array, usable: int,
		sets: Array[PackedByteArray], free: int, mixes: PackedFloat32Array, keep: int) -> Array[PackedByteArray]:
	var found: Array[PackedByteArray] = []
	var costs: PackedFloat32Array = PackedFloat32Array()
	for entries: PackedByteArray in sets:
		var take: int = mini(max_colors, entries.size())
		if take == 0:
			continue
		if _combinations(entries.size(), take) <= COMBINATION_LIMIT:
			var picks: PackedInt32Array = PackedInt32Array()
			for at: int in take:
				picks.append(at)
			while true:
				var choice: PackedByteArray = PackedByteArray()
				for at: int in picks:
					choice.append(entries[at])
				var limit: float = costs[keep - 1] if costs.size() >= keep else INF
				var choice_cost: float = _cost(distances, counts, usable, choice, free, limit, mixes)
				if choice_cost < limit:
					_keep_best(found, costs, choice, choice_cost, keep)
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
			var tried: PackedByteArray = PackedByteArray()
			var cost: float = INF
			for _round: int in take:
				var pick: int = -1
				var pick_cost: float = INF
				for index: int in entries:
					if tried.has(index):
						continue
					var trial: PackedByteArray = tried.duplicate()
					trial.append(index)
					var trial_cost: float = _cost(distances, counts, usable, trial, free, pick_cost, mixes)
					if trial_cost < pick_cost:
						pick_cost = trial_cost
						pick = index
				tried.append(pick)
				cost = pick_cost
			_keep_best(found, costs, tried, cost, keep)
	if found.is_empty():
		found.append(PackedByteArray())
	return found


## Puts `choice` among the `keep` cheapest `found` (kept in order of `costs`);
## an equal cost goes after those already there.
static func _keep_best(found: Array[PackedByteArray], costs: PackedFloat32Array, choice: PackedByteArray,
		cost: float, keep: int) -> void:
	var place: int = costs.size()
	while place > 0 and costs[place - 1] > cost:
		place -= 1
	if place >= keep:
		return
	found.insert(place, choice)
	costs.insert(place, cost)
	if found.size() > keep:
		found.resize(keep)
		costs.resize(keep)


## The total difference with `choice` (and `free`), or a number at least `limit`
## as soon as it reaches it. With `mixes`, mixes of two entries count too.
static func _cost(distances: PackedFloat32Array, counts: PackedInt32Array, usable: int,
		choice: PackedByteArray, free: int, limit: float, mixes: PackedFloat32Array) -> float:
	var total: float = 0.0
	var members: PackedByteArray = choice
	if free >= 0 and not choice.has(free):
		members = choice.duplicate()
		members.append(free)
	var square: int = usable * usable
	for row: int in counts.size():
		var nearest: float = INF
		for index: int in members:
			nearest = minf(nearest, distances[row * usable + index])
		if not mixes.is_empty():
			for first: int in members.size():
				for second: int in range(first + 1, members.size()):
					var a: int = mini(members[first], members[second])
					var b: int = maxi(members[first], members[second])
					nearest = minf(nearest, mixes[row * square + a * usable + b])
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
func judge(shown: Callable, picture_size: Vector2i, background: int,
		_colors: PackedColorArray = PackedColorArray()) -> RuleJudge:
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
