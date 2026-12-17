class_name CellColorsView
extends AttributeView
## The colours each cell shows (M7-05), for any mode with N colours per cell: the
## generic attribute view until a machine has its own (Spectrum ink and paper),
## and what such views build on.
##
## Fields "Colour 1" to "Colour N": the cell's colours, most used first (ties:
## the lower index), -1 when the cell has fewer; a free background is left out
## (it is the document's). A cell with too many colours shows its first N.
## Drawn as N bands from top to bottom, one per colour (a cell with fewer
## repeats the last); a cell showing only a free background is drawn in it.
## Editing a field recolours every pixel of that colour in the cell.

var max_colors: int
var background_free: bool


func _init(cell_size: Vector2i, colors: int, free_background: bool = false,
		view_id: StringName = &"cell_colors", view_name: String = "Cell Colours") -> void:
	super(view_id, view_name, cell_size)
	max_colors = maxi(1, colors)
	background_free = free_background


## The view for a cell rule's cells and colours.
static func of(rule: CellColorsRule) -> CellColorsView:
	return CellColorsView.new(rule.cell, rule.max_colors, rule.background_free)


func fields() -> Array[AttributeField]:
	var made: Array[AttributeField] = []
	for at: int in max_colors:
		made.append(AttributeField.new(StringName("colour_%d" % (at + 1)), "Colour %d" % (at + 1)))
	return made


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	return colors_in(shown, cell_rect(pixel, shown.size))


func describe(shown: AttributePicture, pixel: Vector2i) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for index: int in values(shown, pixel):
		if index >= 0:
			parts.append(str(index))
	return "Colours " + (", ".join(parts) if not parts.is_empty() else "-")


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var used: PackedInt32Array = PackedInt32Array()
			for index: int in colors_in(shown, place):
				if index >= 0:
					used.append(index)
			if used.is_empty():
				used.append(shown.background)
			for band: int in max_colors:
				var from: int = place.position.y + floori(float(place.size.y * band) / max_colors)
				var to: int = place.position.y + floori(float(place.size.y * (band + 1)) / max_colors)
				if to <= from:
					continue
				var index: int = used[mini(band, used.size() - 1)]
				into.fill_rect(Rect2i(place.position.x, from, place.size.x, to - from), shown.color_of(index))


func set_value(shown: AttributePicture, pixel: Vector2i, field: int, value: int) -> bool:
	var place: Rect2i = cell_rect(pixel, shown.size)
	var kept: PackedInt32Array = colors_in(shown, place)
	if field < 0 or field >= kept.size() or kept[field] < 0 or kept[field] == value:
		return false
	var old: int = kept[field]
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			if shown.index_at(x, y) == old:
				shown.set_index(x, y, value)
	return true


func can_edit(field: int) -> bool:
	return field >= 0 and field < max_colors


## A flashing cell swaps its two most used colours.
func render_flash(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var pair: PackedInt32Array = colors_in(shown, place)
			if pair.size() < 2 or pair[1] < 0:
				continue
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					var index: int = shown.index_at(x, y)
					if index == pair[0]:
						into.set_pixel(x, y, shown.color_of(pair[1]))
					elif index == pair[1]:
						into.set_pixel(x, y, shown.color_of(pair[0]))


## The colours of `place`, most used first, padded with -1 to max_colors.
func colors_in(shown: AttributePicture, place: Rect2i) -> PackedInt32Array:
	var counts: PackedInt32Array = shown.counts_in(place)
	var used: Array[int] = []
	for index: int in counts.size():
		if counts[index] > 0 and not (background_free and index == shown.background):
			used.append(index)
	used.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var kept: PackedInt32Array = PackedInt32Array()
	for at: int in max_colors:
		kept.append(used[at] if at < used.size() else -1)
	return kept
