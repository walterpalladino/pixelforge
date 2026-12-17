class_name CellPairView
extends AttributeView
## Cells of two colours that the machine keeps in order (M7-08, M7-10): the ZX
## Spectrum's ink and paper, a C64 hires cell's foreground and background (the
## screen RAM's two nibbles). The first colour shows where the bitmap holds a 1,
## the second where it holds a 0.
##
## The pixels decide which colours a cell shows; the colours kept for the cell
## (TargetCells, in the same order) say which of them is the first, and give the
## colour no pixel shows (the first colour of a cell all background). Without any
## kept, the colour most pixels show is the second. Colours with the same look()
## count as one (the Spectrum's two blacks).
##
## Fields: the two colours (palette entries). Drawn as the second colour with the
## first in a square in the middle (a checkerboard when the cell flashes).
## Painting changes every pixel of the first colour to the new first colour and
## every other pixel to the new second, so a cell that broke the rules comes out
## right, and keeps the new colours.

const FIRST: int = 0
const SECOND: int = 1

var first_name: String
var second_name: String
## The largest palette entry the colours may be.
var largest: int


func _init(view_id: StringName, view_name: String, cell_size: Vector2i, first: String, second: String,
		largest_entry: int = 15) -> void:
	super(view_id, view_name, cell_size)
	first_name = first
	second_name = second
	largest = largest_entry


func fields() -> Array[AttributeField]:
	return [
		AttributeField.new(StringName(first_name.to_snake_case()), first_name, AttributeField.Kind.COLOR, largest),
		AttributeField.new(StringName(second_name.to_snake_case()), second_name, AttributeField.Kind.COLOR, largest),
	]


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	return pair_of(shown, cell_rect(pixel, shown.size))


func can_edit(field: int) -> bool:
	return field == FIRST or field == SECOND


func set_value(shown: AttributePicture, pixel: Vector2i, field: int, value: int) -> bool:
	if not can_edit(field):
		return false
	var wanted: PackedInt32Array = PackedInt32Array()
	wanted.resize(fields().size())
	wanted.fill(-1)
	wanted[field] = value
	return paint(shown, pixel, wanted)


func paint(shown: AttributePicture, pixel: Vector2i, wanted: PackedInt32Array) -> bool:
	var place: Rect2i = cell_rect(pixel, shown.size)
	if not place.has_area():
		return false
	var now: PackedInt32Array = pair_of(shown, place)
	var first: int = wanted[FIRST] if wanted.size() > FIRST and wanted[FIRST] >= 0 else now[FIRST]
	var second: int = wanted[SECOND] if wanted.size() > SECOND and wanted[SECOND] >= 0 else now[SECOND]
	return repaint(shown, place, now, first, second)


## Gives `place` the colours `first` and `second` (either may be -1: none),
## its pixels mapped from the colours `now` holds; keeps them in the cells.
## Whether anything changed.
func repaint(shown: AttributePicture, place: Rect2i, now: PackedInt32Array, first: int, second: int) -> bool:
	var changed: bool = false
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = shown.index_at(x, y)
			var target: int = first if is_first(index, now[FIRST], now[SECOND]) else second
			if target >= 0 and target != index:
				shown.set_index(x, y, target)
				changed = true
	if shown.cells != null:
		var kept: PackedInt32Array = PackedInt32Array([first, second])
		if shown.cells.colors_at(place.position) != kept:
			shown.cells.set_colors(shown.cells.cell_at(place.position), kept)
			changed = true
	return changed


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var pair: PackedInt32Array = pair_of(shown, place)
			into.fill_rect(place, shown.color_of(pair[SECOND] if pair[SECOND] >= 0 else pair[FIRST]))
			if pair[FIRST] < 0 or pair[SECOND] < 0:
				continue
			var flashing: bool = shown.cells != null and shown.cells.flags_at(place.position) & TargetCells.FLAG_FLASH != 0
			var first: Color = shown.color_of(pair[FIRST])
			var margin: Vector2i = Vector2i(floori(cell.x / 4.0), floori(cell.y / 4.0))
			var square: Rect2i = Rect2i(place.position + margin, cell - margin * 2).intersection(place)
			for y: int in range(square.position.y, square.end.y):
				for x: int in range(square.position.x, square.end.x):
					if not flashing or (x + y) % 2 == 0:
						into.set_pixel(x, y, first)


## The other half of a flash: pixels of the first colour show the second, and
## the rest the first.
func render_flash(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var pair: PackedInt32Array = pair_of(shown, place)
			if pair[FIRST] < 0 or pair[SECOND] < 0:
				continue
			var first: Color = shown.color_of(pair[FIRST])
			var second: Color = shown.color_of(pair[SECOND])
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					into.set_pixel(x, y, second if is_first(shown.index_at(x, y), pair[FIRST], pair[SECOND]) else first)


## The cell's [first, second] colours as its pixels and the kept colours say
## (-1 for one it has none of).
func pair_of(shown: AttributePicture, place: Rect2i) -> PackedInt32Array:
	return resolve(shown_entries(shown, place), kept_of(shown, place))


## The colours the cell keeps, [first, second] (-1 for none).
func kept_of(shown: AttributePicture, place: Rect2i) -> PackedInt32Array:
	if shown.cells == null:
		return PackedInt32Array([-1, -1])
	var kept: PackedInt32Array = shown.cells.colors_at(place.position)
	kept.resize(2)
	return kept


## The colours `place` shows, one entry per look, most used first (ties: the
## lower look); each the entry most of that look's pixels use.
func shown_entries(shown: AttributePicture, place: Rect2i) -> PackedInt32Array:
	var indices: PackedInt32Array = PackedInt32Array()
	var counts: PackedInt32Array = PackedInt32Array()
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = shown.index_at(x, y)
			var at: int = indices.find(index)
			if at < 0:
				indices.append(index)
				counts.append(1)
			else:
				counts[at] += 1
	var looks: PackedInt32Array = PackedInt32Array()
	var look_counts: PackedInt32Array = PackedInt32Array()
	var entries: PackedInt32Array = PackedInt32Array()
	var entry_counts: PackedInt32Array = PackedInt32Array()
	for at: int in indices.size():
		var shade: int = look(indices[at])
		var found: int = looks.find(shade)
		if found < 0:
			looks.append(shade)
			look_counts.append(counts[at])
			entries.append(indices[at])
			entry_counts.append(counts[at])
		else:
			look_counts[found] += counts[at]
			if counts[at] > entry_counts[found]:
				entries[found] = indices[at]
				entry_counts[found] = counts[at]
	var order: Array[int] = []
	for at: int in looks.size():
		order.append(at)
	order.sort_custom(func(a: int, b: int) -> bool:
		return look_counts[a] > look_counts[b] or (look_counts[a] == look_counts[b] and looks[a] < looks[b]))
	var sorted: PackedInt32Array = PackedInt32Array()
	for at: int in order:
		sorted.append(entries[at])
	return sorted


## [first, second] from the colours shown (most used first) and those kept.
func resolve(entries: PackedInt32Array, kept: PackedInt32Array) -> PackedInt32Array:
	var first: int = -1
	var second: int = -1
	if entries.size() >= 2:
		if same(entries[0], kept[FIRST]) or same(entries[1], kept[SECOND]):
			first = entries[0]
			second = entries[1]
		else:
			first = entries[1]
			second = entries[0]
	elif entries.size() == 1:
		if same(entries[0], kept[FIRST]) and not same(entries[0], kept[SECOND]):
			first = entries[0]
			second = kept[SECOND]
		else:
			second = entries[0]
			first = kept[FIRST]
	return PackedInt32Array([first, second])


## The colour entry `index` shows, one number for entries that look the same.
func look(index: int) -> int:
	return index


func same(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and look(a) == look(b)


## Whether a pixel of entry `index` takes the first colour in a cell of these.
func is_first(index: int, first: int, second: int) -> bool:
	return first >= 0 and same(index, first) and not same(index, second)
