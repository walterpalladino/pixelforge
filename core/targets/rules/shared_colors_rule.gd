class_name SharedColorsRule
extends CellColorsRule
## Cells with a few colours of their own beside a few colours the whole picture
## shares (M7-12): a C64 multicolour sprite has one colour of its own ($D027+n)
## and two multicolours every sprite shares ($D025, $D026), besides the
## transparent background. A cell is right when, with the same `shared_colors`
## entries for every cell, it needs at most `own_colors` more.
##
## Which entries are shared is not stored: the rule takes the ones that leave the
## fewest cells broken (best_shared()), so a change in one cell can break or mend
## others, and a place is the whole picture. Entries 64 and up are not counted
## (the C64 has 16).

## Entries are counted in one 64-bit mask per cell.
const MAX_ENTRIES: int = 64

var own_colors: int
var shared_colors: int
## What a cell is called in messages ("Sprite").
var place_name: String


func _init(cell_size: Vector2i, own: int, shared: int, free_background: bool = true,
		rule_name: String = "Shared colours", place_word: String = "Cell") -> void:
	super(cell_size, own + shared, free_background, rule_name)
	own_colors = maxi(0, own)
	shared_colors = maxi(0, shared)
	place_name = place_word


## The whole picture: which colours are shared depends on every cell.
func places(area: Rect2i, picture_size: Vector2i) -> Rect2i:
	var whole: Rect2i = Rect2i(Vector2i.ZERO, picture_size)
	return whole if area.intersects(whole) else Rect2i()


func check(picture: Image, background: int, area: Rect2i,
		_colors: PackedColorArray = PackedColorArray()) -> Array[TargetClash]:
	var clashes: Array[TargetClash] = []
	var counted: Census = census(picture, background, cell, background_free)
	var shared: int = best_shared(counted, shared_colors, own_colors)
	for at: int in counted.masks.size():
		var place: Rect2i = counted.places[at]
		if place.intersects(area) and _own(counted.masks[at], shared) > own_colors:
			clashes.append(TargetClash.new(place, _problem(_own(counted.masks[at], shared))))
	return clashes


## Each broken cell keeps the shared colours, the background when it is free, and
## its most used other colours (ties keep the lower index); its other pixels take
## the nearest kept colour.
func fix(picture: Image, colors: PackedColorArray, background: int, area: Rect2i) -> int:
	var counted: Census = census(picture, background, cell, background_free)
	var shared: int = best_shared(counted, shared_colors, own_colors)
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var fixed: int = 0
	for at: int in counted.masks.size():
		var place: Rect2i = counted.places[at]
		if not place.intersects(area) or _own(counted.masks[at], shared) <= own_colors:
			continue
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(256)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				counts[TargetRule.index_at(data, width, x, y, background)] += 1
		var kept: PackedByteArray = PackedByteArray()
		for index: int in MAX_ENTRIES:
			if shared & (1 << index):
				kept.append(index)
		if background_free and not kept.has(background):
			kept.append(background)
		var others: Array[int] = []
		for index: int in counts.size():
			if counts[index] > 0 and not kept.has(index):
				others.append(index)
		others.sort_custom(func(a: int, b: int) -> bool:
			return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
		for index: int in others.slice(0, own_colors):
			kept.append(index)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				var index: int = TargetRule.index_at(data, width, x, y, background)
				if kept.has(index):
					continue
				var offset: int = (y * width + x) * 2
				data[offset] = TargetRule.nearest_allowed(index, kept, colors)
				data[offset + 1] = IndexImage.OPAQUE
		fixed += 1
	if fixed > 0:
		picture.set_data(width, picture.get_height(), false, IndexImage.FORMAT, data)
	return fixed


func refusal(shown: Callable, picture_size: Vector2i, background: int, pixel: Vector2i, index: int,
		_colors: PackedColorArray = PackedColorArray()) -> String:
	return judge(shown, picture_size, background).refusal(pixel, index)


func judge(shown: Callable, picture_size: Vector2i, background: int,
		_colors: PackedColorArray = PackedColorArray()) -> RuleJudge:
	return SharedJudge.new(self, shown, picture_size, background)


## Short: the status bar shows it beside the pointer's pixel and colour.
func _problem(own: int) -> String:
	return "%s: %d colours of its own, %d allowed." % [place_name, own, own_colors]


## How many entries of `mask` are not in `shared`.
static func _own(mask: int, shared: int) -> int:
	return bits_in(mask & ~shared)


static func bits_in(mask: int) -> int:
	var count: int = 0
	var rest: int = mask
	while rest != 0:
		rest &= rest - 1
		count += 1
	return count


## The entries each cell of `picture` (RG8; clear pixels show `background`) shows,
## cells row by row, with how many pixels and cells show each entry. The
## background is left out when it is free.
static func census(picture: Image, background: int, cell_size: Vector2i, free_background: bool) -> Census:
	var counted: Census = Census.new()
	var data: PackedByteArray = picture.get_data()
	var size: Vector2i = picture.get_size()
	for top: int in range(0, size.y, cell_size.y):
		for left: int in range(0, size.x, cell_size.x):
			var place: Rect2i = Rect2i(left, top, cell_size.x, cell_size.y).intersection(Rect2i(Vector2i.ZERO, size))
			var mask: int = 0
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					var index: int = TargetRule.index_at(data, size.x, x, y, background)
					if index >= MAX_ENTRIES or (free_background and index == background):
						continue
					mask |= 1 << index
					counted.pixels[index] += 1
			for index: int in MAX_ENTRIES:
				if mask & (1 << index):
					counted.cells[index] += 1
			counted.masks.append(mask)
			counted.places.append(place)
	return counted


## The `shared` entries (a mask) that leave the fewest cells needing more than
## `own` other entries. Ties go to the most entries of `preferred` (a mask: the
## shared colours kept for the cells), then to entries more cells show, then more
## pixels, then lower entries. When the picture shows `shared` entries or fewer,
## they are all shared.
static func best_shared(counted: Census, shared: int, own: int, preferred: int = 0) -> int:
	var used: int = 0
	for mask: int in counted.masks:
		used |= mask
	var entries: PackedInt32Array = PackedInt32Array()
	for index: int in MAX_ENTRIES:
		if used & (1 << index):
			entries.append(index)
	if entries.size() <= shared:
		return used
	var best: int = 0
	var best_score: PackedInt64Array = PackedInt64Array()
	var picks: PackedInt32Array = PackedInt32Array()
	for at: int in shared:
		picks.append(at)
	while true:
		var choice: int = 0
		var cells: int = 0
		var pixels: int = 0
		for at: int in picks:
			choice |= 1 << entries[at]
			cells += counted.cells[entries[at]]
			pixels += counted.pixels[entries[at]]
		var broken: int = 0
		for mask: int in counted.masks:
			if _own(mask, choice) > own:
				broken += 1
		var score: PackedInt64Array = PackedInt64Array([-broken, bits_in(choice & preferred), cells, pixels])
		if best_score.is_empty() or _beats(score, best_score):
			best_score = score
			best = choice
		var moved: int = shared - 1
		while moved >= 0 and picks[moved] == entries.size() - shared + moved:
			moved -= 1
		if moved < 0:
			break
		picks[moved] += 1
		for after: int in range(moved + 1, shared):
			picks[after] = picks[after - 1] + 1
	return best


## How many cells of `counted` break with the best shared entries.
static func fewest_broken(counted: Census, shared: int, own: int) -> int:
	var choice: int = best_shared(counted, shared, own)
	var broken: int = 0
	for mask: int in counted.masks:
		if _own(mask, choice) > own:
			broken += 1
	return broken


static func _beats(score: PackedInt64Array, other: PackedInt64Array) -> bool:
	for at: int in score.size():
		if score[at] != other[at]:
			return score[at] > other[at]
	return false


## What census() counts.
class Census:
	## One per cell, row by row: bit n set when the cell shows entry n.
	var masks: PackedInt64Array = PackedInt64Array()
	var places: Array[Rect2i] = []
	## Per entry: how many pixels and how many cells show it.
	var pixels: PackedInt64Array = PackedInt64Array()
	var cells: PackedInt64Array = PackedInt64Array()

	func _init() -> void:
		pixels.resize(MAX_ENTRIES)
		cells.resize(MAX_ENTRIES)


## Strict mode's judge: counts every cell once, then keeps the counts up to date
## and only works out the shared entries again when a cell's set of entries would
## change, or pixel counts that settle ties. Refuses a write that leaves more
## cells broken than now (a cell already broken can be painted).
class SharedJudge extends RuleJudge:
	var _counted: Census = null
	## Per cell, pixels per entry (256 each).
	var _counts: Array[PackedInt32Array] = []
	var _columns: int = 0
	var _fewest: int = 0
	var _shared: int = 0

	func refusal(pixel: Vector2i, index: int) -> String:
		var rule: SharedColorsRule = _rule as SharedColorsRule
		_count()
		var at: int = _cell_of(pixel)
		var old: int = _shown.call(pixel.x, pixel.y)
		var mask: int = _changed_mask(at, old, index)
		if mask == _counted.masks[at] or SharedColorsRule._own(_counted.masks[at], _shared) > rule.own_colors:
			return ""
		var before: int = _counted.masks[at]
		_counted.masks[at] = mask
		var fewest: int = SharedColorsRule.fewest_broken(_counted, rule.shared_colors, rule.own_colors)
		_counted.masks[at] = before
		if fewest <= _fewest:
			return ""
		# Told against the colours shared now.
		var own: int = SharedColorsRule._own(mask, _shared)
		if own > rule.own_colors:
			return rule._problem(own)
		return "%s: no shared colours would suit every %s." % [rule.place_name, rule.place_name.to_lower()]

	func wrote(pixel: Vector2i, old: int, index: int) -> void:
		if _counted == null:
			return
		var at: int = _cell_of(pixel)
		var mask: int = _changed_mask(at, old, index)
		_counts[at][old] -= 1
		_counts[at][index] += 1
		if _counts_entry(old):
			_counted.pixels[old] -= 1
		if _counts_entry(index):
			_counted.pixels[index] += 1
		if mask != _counted.masks[at]:
			for entry: int in SharedColorsRule.MAX_ENTRIES:
				var bit: int = 1 << entry
				if (mask & bit) != (_counted.masks[at] & bit):
					_counted.cells[entry] += 1 if mask & bit else -1
			_counted.masks[at] = mask
		_settle()

	func forget() -> void:
		_counted = null
		_counts.clear()

	func _cell_of(pixel: Vector2i) -> int:
		var cell: Vector2i = (_rule as SharedColorsRule).cell
		return floori(float(pixel.y) / cell.y) * _columns + floori(float(pixel.x) / cell.x)

	## The cell's mask once one of its pixels goes from `old` to `index`.
	func _changed_mask(at: int, old: int, index: int) -> int:
		var mask: int = _counted.masks[at]
		if old == index:
			return mask
		if _counts[at][old] == 1 and _counts_entry(old):
			mask &= ~(1 << old)
		if _counts_entry(index):
			mask |= 1 << index
		return mask

	func _counts_entry(index: int) -> bool:
		var rule: SharedColorsRule = _rule as SharedColorsRule
		return index < SharedColorsRule.MAX_ENTRIES and not (rule.background_free and index == _background)

	func _count() -> void:
		if _counted != null:
			return
		var rule: SharedColorsRule = _rule as SharedColorsRule
		_counted = Census.new()
		_columns = ceili(float(_size.x) / rule.cell.x)
		for top: int in range(0, _size.y, rule.cell.y):
			for left: int in range(0, _size.x, rule.cell.x):
				var place: Rect2i = Rect2i(left, top, rule.cell.x, rule.cell.y).intersection(Rect2i(Vector2i.ZERO, _size))
				var counts: PackedInt32Array = PackedInt32Array()
				counts.resize(256)
				var mask: int = 0
				for y: int in range(place.position.y, place.end.y):
					for x: int in range(place.position.x, place.end.x):
						var shown_index: int = _shown.call(x, y)
						counts[shown_index] += 1
						if _counts_entry(shown_index):
							mask |= 1 << shown_index
							_counted.pixels[shown_index] += 1
				for entry: int in SharedColorsRule.MAX_ENTRIES:
					if mask & (1 << entry):
						_counted.cells[entry] += 1
				_counts.append(counts)
				_counted.masks.append(mask)
				_counted.places.append(place)
		_settle()

	func _settle() -> void:
		var rule: SharedColorsRule = _rule as SharedColorsRule
		_shared = SharedColorsRule.best_shared(_counted, rule.shared_colors, rule.own_colors)
		_fewest = SharedColorsRule.fewest_broken(_counted, rule.shared_colors, rule.own_colors)
