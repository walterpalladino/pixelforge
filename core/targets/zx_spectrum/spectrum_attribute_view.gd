class_name SpectrumAttributeView
extends AttributeView
## The ZX Spectrum's attributes (M7-08): each 8×8 cell's Ink and Paper (palette
## entries, in the cell's half: 0-7 normal, 8-15 bright), BRIGHT and FLASH, as the
## machine keeps them in its attribute byte.
##
## The pixels decide which colours a cell shows; the colours kept for the cell
## (TargetCells: ink, paper) say which of them is the ink, and give the colour no
## pixel shows (the ink of a cell all paper). Without any kept, the colour most
## pixels show is the paper. Black is the same in both halves and BRIGHT comes
## from the cell's other colours (or the kept ones).
##
## Drawn as the paper with the ink in a square in the middle (a checkerboard of
## ink and paper when the cell flashes). Painting changes every ink pixel to the
## new ink and every other pixel to the new paper, so a cell that broke the rules
## comes out right.

const INK: int = 0
const PAPER: int = 1
const BRIGHT: int = 2
const FLASH: int = 3


func _init(cell_size: Vector2i = Vector2i(8, 8)) -> void:
	super(&"ink_paper", "Ink & Paper", cell_size)


func fields() -> Array[AttributeField]:
	return [
		AttributeField.new(&"ink", "Ink", AttributeField.Kind.COLOR, 15),
		AttributeField.new(&"paper", "Paper", AttributeField.Kind.COLOR, 15),
		AttributeField.new(&"bright", "Bright", AttributeField.Kind.FLAG),
		AttributeField.new(&"flash", "Flash", AttributeField.Kind.FLAG),
	]


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	return attribute_of(shown, cell_rect(pixel, shown.size))


func can_edit(field: int) -> bool:
	return field >= INK and field <= FLASH


func set_value(shown: AttributePicture, pixel: Vector2i, field: int, value: int) -> bool:
	if not can_edit(field):
		return false
	var wanted: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1])
	wanted[field] = value
	return paint(shown, pixel, wanted)


## Ink and paper may be any colour: BRIGHT follows a colour asked for (the ink
## first) unless BRIGHT is asked for too, and moves the other colour to its half.
func paint(shown: AttributePicture, pixel: Vector2i, wanted: PackedInt32Array) -> bool:
	var place: Rect2i = cell_rect(pixel, shown.size)
	if not place.has_area():
		return false
	var now: PackedInt32Array = attribute_of(shown, place)
	var asked: PackedInt32Array = wanted.duplicate()
	asked.resize(4)
	for at: int in range(wanted.size(), 4):
		asked[at] = -1
	var ink: int = asked[INK] if asked[INK] >= 0 else now[INK]
	var paper: int = asked[PAPER] if asked[PAPER] >= 0 else now[PAPER]
	var bright: bool = now[BRIGHT] == 1
	if asked[BRIGHT] >= 0:
		bright = asked[BRIGHT] == 1
	elif asked[INK] >= 0 and not SpectrumCellRule.is_black(asked[INK]):
		bright = SpectrumCellRule.is_bright(asked[INK])
	elif asked[PAPER] >= 0 and not SpectrumCellRule.is_black(asked[PAPER]):
		bright = SpectrumCellRule.is_bright(asked[PAPER])
	ink = entry(ink, bright)
	paper = entry(paper, bright)
	var flash: bool = asked[FLASH] == 1 if asked[FLASH] >= 0 else now[FLASH] == 1
	var changed: bool = false
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = shown.index_at(x, y)
			var target: int = ink if is_ink(index, now[INK], now[PAPER]) else paper
			if target >= 0 and target != index:
				shown.set_index(x, y, target)
				changed = true
	if shown.cells != null:
		var cells: TargetCells = shown.cells
		var number: int = cells.cell_at(place.position)
		var kept: PackedInt32Array = PackedInt32Array([ink, paper])
		if cells.colors_at(place.position) != kept:
			cells.set_colors(number, kept)
			changed = true
		var flags: int = cells.flags_at(place.position)
		var new_flags: int = flags | TargetCells.FLAG_FLASH if flash else flags & ~TargetCells.FLAG_FLASH
		if new_flags != flags:
			cells.set_flags(number, new_flags)
			changed = true
	return changed


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var kept: PackedInt32Array = attribute_of(shown, place)
			var paper: Color = shown.color_of(kept[PAPER] if kept[PAPER] >= 0 else kept[INK])
			into.fill_rect(place, paper)
			if kept[INK] < 0 or kept[PAPER] < 0:
				continue
			var ink: Color = shown.color_of(kept[INK])
			var margin: Vector2i = Vector2i(floori(cell.x / 4.0), floori(cell.y / 4.0))
			var square: Rect2i = Rect2i(place.position + margin, cell - margin * 2).intersection(place)
			for y: int in range(square.position.y, square.end.y):
				for x: int in range(square.position.x, square.end.x):
					if kept[FLASH] == 0 or (x + y) % 2 == 0:
						into.set_pixel(x, y, ink)


## The other half of a flash: ink pixels show the paper and the rest the ink.
func render_flash(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var kept: PackedInt32Array = attribute_of(shown, place)
			if kept[INK] < 0 or kept[PAPER] < 0:
				continue
			var ink: Color = shown.color_of(kept[INK])
			var paper: Color = shown.color_of(kept[PAPER])
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					into.set_pixel(x, y, paper if is_ink(shown.index_at(x, y), kept[INK], kept[PAPER]) else ink)


## The cell's [ink, paper, bright, flash]: ink and paper as entries in the cell's
## half (-1 when the cell has none: no pixel shows it and none is kept).
func attribute_of(shown: AttributePicture, place: Rect2i) -> PackedInt32Array:
	# The colours shown, as looks (both blacks are one), most used first, each
	# with the entry most of its pixels use.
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
		var look: int = SpectrumCellRule.look(indices[at])
		var found: int = looks.find(look)
		if found < 0:
			looks.append(look)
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
	var kept: PackedInt32Array = PackedInt32Array([-1, -1])
	var flags: int = 0
	if shown.cells != null:
		kept = shown.cells.colors_at(place.position)
		flags = shown.cells.flags_at(place.position)
	var ink: int = -1
	var paper: int = -1
	if order.size() >= 2:
		var most: int = entries[order[0]]
		var next: int = entries[order[1]]
		if _same(most, kept[INK]) or _same(next, kept[PAPER]):
			ink = most
			paper = next
		else:
			ink = next
			paper = most
	elif order.size() == 1:
		var only: int = entries[order[0]]
		if _same(only, kept[INK]) and not _same(only, kept[PAPER]):
			ink = only
			paper = kept[PAPER]
		else:
			paper = only
			ink = kept[INK]
	# BRIGHT: what the pixels show first, then the kept colours.
	var bright: bool = false
	var known: bool = false
	var witnesses: PackedInt32Array = PackedInt32Array()
	for at: int in order.slice(0, 2):
		witnesses.append(entries[at])
	witnesses.append_array(kept)
	for index: int in witnesses:
		if not known and index >= 0 and not SpectrumCellRule.is_black(index):
			bright = SpectrumCellRule.is_bright(index)
			known = true
	if not known:
		for index: int in [kept[PAPER], kept[INK]]:
			if not known and index >= 0:
				bright = SpectrumCellRule.is_bright(index)
				known = true
	return PackedInt32Array([entry(ink, bright), entry(paper, bright), 1 if bright else 0,
		1 if flags & TargetCells.FLAG_FLASH != 0 else 0])


## Colour `index` in the bright (or normal) half, black included; -1 stays.
static func entry(index: int, bright: bool) -> int:
	if index < 0:
		return -1
	return (index & 7) + (8 if bright else 0)


## Whether a pixel of entry `index` is ink in a cell of this ink and paper.
static func is_ink(index: int, ink: int, paper: int) -> bool:
	return ink >= 0 and _same(index, ink) and not _same(index, paper)


static func _same(a: int, b: int) -> bool:
	return a >= 0 and b >= 0 and SpectrumCellRule.look(a) == SpectrumCellRule.look(b)
