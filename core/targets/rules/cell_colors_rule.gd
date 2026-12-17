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
