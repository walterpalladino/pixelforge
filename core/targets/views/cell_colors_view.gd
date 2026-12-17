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


func values(picture: Image, background: int, pixel: Vector2i) -> PackedInt32Array:
	return _colors_of(picture.get_data(), picture.get_width(), cell_rect(pixel, picture.get_size()), background)


func describe(picture: Image, background: int, pixel: Vector2i) -> String:
	var shown: PackedInt32Array = values(picture, background, pixel)
	var parts: PackedStringArray = PackedStringArray()
	for index: int in shown:
		if index >= 0:
			parts.append(str(index))
	return "Colours " + (", ".join(parts) if not parts.is_empty() else "-")


func render(picture: Image, background: int, colors: PackedColorArray, area: Rect2i, into: Image) -> void:
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var whole: Rect2i = cells_of(area, picture.get_size())
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var shown: PackedInt32Array = _colors_of(data, width, place, background)
			var used: PackedInt32Array = PackedInt32Array()
			for index: int in shown:
				if index >= 0:
					used.append(index)
			if used.is_empty():
				used.append(background)
			for band: int in max_colors:
				var from: int = place.position.y + floori(float(place.size.y * band) / max_colors)
				var to: int = place.position.y + floori(float(place.size.y * (band + 1)) / max_colors)
				if to <= from:
					continue
				var index: int = used[mini(band, used.size() - 1)]
				into.fill_rect(Rect2i(place.position.x, from, place.size.x, to - from), _color(colors, index))


func set_value(picture: Image, background: int, pixel: Vector2i, field: int, value: int) -> bool:
	var place: Rect2i = cell_rect(pixel, picture.get_size())
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var shown: PackedInt32Array = _colors_of(data, width, place, background)
	if field < 0 or field >= shown.size() or shown[field] < 0 or shown[field] == value:
		return false
	var old: int = shown[field]
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			if TargetRule.index_at(data, width, x, y, background) == old:
				var at: int = (y * width + x) * 2
				data[at] = value
				data[at + 1] = IndexImage.OPAQUE
	picture.set_data(width, picture.get_height(), false, IndexImage.FORMAT, data)
	return true


func can_edit(field: int) -> bool:
	return field >= 0 and field < max_colors


## The cell's colours, most used first, padded with -1 to max_colors.
func _colors_of(data: PackedByteArray, width: int, place: Rect2i, background: int) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array()
	counts.resize(256)
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			counts[TargetRule.index_at(data, width, x, y, background)] += 1
	var used: Array[int] = []
	for index: int in counts.size():
		if counts[index] > 0 and not (background_free and index == background):
			used.append(index)
	used.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var shown: PackedInt32Array = PackedInt32Array()
	for at: int in max_colors:
		shown.append(used[at] if at < used.size() else -1)
	return shown


static func _color(colors: PackedColorArray, index: int) -> Color:
	var color: Color = colors[index] if index >= 0 and index < colors.size() else Color.BLACK
	color.a = 1.0
	return color
