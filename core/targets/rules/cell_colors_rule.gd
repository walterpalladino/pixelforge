class_name CellColorsRule
extends TargetRule
## At most `max_colors` different indices in each cell of the picture: 2 in each
## 8×8 cell for the ZX Spectrum (ink and paper) and C64 hires, 3 in each 4×8 cell
## for C64 multicolour, whose shared background colour is free (`background_free`).
## Cells start at the picture's top left corner. Machines with more to say about a
## cell (the Spectrum's shared BRIGHT bit) extend this and override cell_problem().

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
