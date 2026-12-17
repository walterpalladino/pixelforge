class_name CellSlotsView
extends AttributeView
## Cells whose colours the machine keeps in numbered places ("slots"), with a
## background shared by the whole picture (M7-11): a C64 multicolour cell's
## screen RAM high and low nibbles and its colour RAM, beside the $D021
## background. Bit pairs 01, 10 and 11 show the slots, 00 the background.
##
## The pixels decide which colours a cell shows; the colours kept for it
## (TargetCells, slot by slot) say which slot each sits in, and keep a colour no
## pixel shows. A colour shown but not kept takes the first slot whose kept colour
## is not shown (most used first); slots left over keep their colour. Pixels of the
## document's background colour are the background (when `background_free`).
##
## Fields: one colour per slot. Drawn as bands from the top: the background, then
## each slot (a slot with no colour shows the background). Painting a slot
## recolours its pixels and keeps the new colour.
##
## Shared slots (`shared_slots`, M7-12: a C64 multicolour sprite's two
## multicolours) hold the same colours in every cell: the ones
## SharedColorsRule.best_shared() finds for the whole picture, those kept for the
## first cell that keeps them all going first and in their places. The other
## slots hold each cell's own colours as above. Shared slots cannot be painted.

var slot_names: PackedStringArray
var background_free: bool
## The largest palette entry a slot may hold.
var largest: int
## The slots every cell shares, in order.
var shared_slots: PackedInt32Array


func _init(view_id: StringName, view_name: String, cell_size: Vector2i, names: PackedStringArray,
		free_background: bool = true, largest_entry: int = 15, shared: PackedInt32Array = PackedInt32Array()) -> void:
	super(view_id, view_name, cell_size)
	slot_names = names
	background_free = free_background
	largest = largest_entry
	shared_slots = shared


func fields() -> Array[AttributeField]:
	var made: Array[AttributeField] = []
	for slot_name: String in slot_names:
		made.append(AttributeField.new(StringName(slot_name.to_snake_case()), slot_name,
			AttributeField.Kind.COLOR, largest))
	return made


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	return slots_of(shown, cell_rect(pixel, shown.size))


func can_edit(field: int) -> bool:
	return field >= 0 and field < slot_names.size() and not shared_slots.has(field)


func set_value(shown: AttributePicture, pixel: Vector2i, field: int, value: int) -> bool:
	if not can_edit(field):
		return false
	var wanted: PackedInt32Array = PackedInt32Array()
	wanted.resize(slot_names.size())
	wanted.fill(-1)
	wanted[field] = value
	return paint(shown, pixel, wanted)


func paint(shown: AttributePicture, pixel: Vector2i, wanted: PackedInt32Array) -> bool:
	var place: Rect2i = cell_rect(pixel, shown.size)
	if not place.has_area():
		return false
	var now: PackedInt32Array = slots_of(shown, place)
	var after: PackedInt32Array = now.duplicate()
	for slot: int in mini(wanted.size(), after.size()):
		if wanted[slot] >= 0 and not shared_slots.has(slot):
			after[slot] = wanted[slot]
	var changed: bool = false
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = shown.index_at(x, y)
			var slot: int = slot_for(index, now, shown.background)
			if slot >= 0 and after[slot] >= 0 and after[slot] != index:
				shown.set_index(x, y, after[slot])
				changed = true
	if shown.cells != null and shown.cells.colors_at(place.position) != after:
		shown.cells.set_colors(shown.cells.cell_at(place.position), after)
		changed = true
	return changed


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	var bands: int = slot_names.size() + (1 if background_free else 0)
	var shared: PackedInt32Array = shared_of(shown)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var slots: PackedInt32Array = slots_of(shown, place, shared)
			var colours: PackedInt32Array = PackedInt32Array()
			if background_free:
				colours.append(shown.background)
			for index: int in slots:
				colours.append(index if index >= 0 else shown.background)
			for band: int in bands:
				var from: int = place.position.y + floori(float(place.size.y * band) / bands)
				var to: int = place.position.y + floori(float(place.size.y * (band + 1)) / bands)
				if to > from:
					into.fill_rect(Rect2i(place.position.x, from, place.size.x, to - from), shown.color_of(colours[band]))


## The colours of `place`'s slots, as its pixels and the kept colours say (-1
## for a slot with none). `shared` is shared_of(shown), worked out when empty.
func slots_of(shown: AttributePicture, place: Rect2i, shared: PackedInt32Array = PackedInt32Array()) -> PackedInt32Array:
	if not shared_slots.is_empty() and shared.is_empty():
		shared = shared_of(shown)
	var counts: PackedInt32Array = shown.counts_in(place)
	var colours: Array[int] = []
	for index: int in counts.size():
		if counts[index] > 0 and not (background_free and index == shown.background) and not shared.has(index):
			colours.append(index)
	colours.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b] or (counts[a] == counts[b] and a < b))
	var kept: PackedInt32Array = PackedInt32Array()
	kept.resize(slot_names.size())
	kept.fill(-1)
	if shown.cells != null:
		var stored: PackedInt32Array = shown.cells.colors_at(place.position)
		for slot: int in mini(stored.size(), kept.size()):
			kept[slot] = stored[slot]
	var slots: PackedInt32Array = PackedInt32Array()
	slots.resize(kept.size())
	slots.fill(-1)
	for at: int in shared_slots.size():
		slots[shared_slots[at]] = shared[at] if shared[at] >= 0 else -2
	var unplaced: Array[int] = []
	for index: int in colours:
		var at: int = kept.find(index)
		if at >= 0 and slots[at] == -1:
			slots[at] = index
		else:
			unplaced.append(index)
	for index: int in unplaced:
		for slot: int in slots.size():
			if slots[slot] == -1 and not colours.has(kept[slot]):
				slots[slot] = index
				break
	for slot: int in slots.size():
		if slots[slot] == -2:
			slots[slot] = -1
		elif slots[slot] < 0:
			slots[slot] = kept[slot]
	return slots


## The colours of the shared slots, in order (-1 for none; empty without shared
## slots): see the class notes.
func shared_of(shown: AttributePicture) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	if shared_slots.is_empty():
		return result
	result.resize(shared_slots.size())
	result.fill(-1)
	var kept: PackedInt32Array = PackedInt32Array()
	kept.resize(shared_slots.size())
	kept.fill(-1)
	if shown.cells != null:
		for at: int in shown.cells.grid.x * shown.cells.grid.y:
			var origin: Vector2i = Vector2i(at % shown.cells.grid.x, floori(float(at) / shown.cells.grid.x))
			var stored: PackedInt32Array = shown.cells.colors_at(origin * shown.cells.cell)
			var found: PackedInt32Array = PackedInt32Array()
			for slot: int in shared_slots:
				if slot < stored.size() and stored[slot] >= 0:
					found.append(stored[slot])
			if found.size() == shared_slots.size():
				kept = found
				break
	var preferred: int = 0
	for index: int in kept:
		if index >= 0 and index < SharedColorsRule.MAX_ENTRIES:
			preferred |= 1 << index
	var counted: SharedColorsRule.Census = SharedColorsRule.census(shown.picture, shown.background, cell,
		background_free)
	var own: int = slot_names.size() - shared_slots.size()
	var mask: int = SharedColorsRule.best_shared(counted, shared_slots.size(), own, preferred)
	var others: Array[int] = []
	for index: int in SharedColorsRule.MAX_ENTRIES:
		if mask & (1 << index):
			var at: int = kept.find(index)
			if at >= 0 and result[at] < 0:
				result[at] = index
			else:
				others.append(index)
	others.sort_custom(func(a: int, b: int) -> bool:
		return counted.pixels[a] > counted.pixels[b] or (counted.pixels[a] == counted.pixels[b] and a < b))
	for index: int in others:
		result[result.find(-1)] = index
	for at: int in result.size():
		if result[at] < 0 and kept[at] >= 0 and not result.has(kept[at]):
			result[at] = kept[at]
	return result


## The slot a pixel of entry `index` sits in: -1 for the background; a colour in
## no slot (a cell with too many) goes in the first.
func slot_for(index: int, slots: PackedInt32Array, background: int) -> int:
	if background_free and index == background:
		return -1
	var at: int = slots.find(index)
	return at if at >= 0 else 0
