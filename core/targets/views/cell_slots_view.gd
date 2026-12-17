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
## recolours its pixels and keeps the new colour; painting it a colour another
## slot of the cell holds moves that colour there instead, its pixels as they
## are, and the two slots swap (M7-13: so a colour can be moved into the colour
## RAM). See paint_slots().
##
## A view may present only some of the slots (`presented`, M7-13: the C64's
## Screen RAM and Colour RAM views, made with part()): its fields are those slots,
## drawn as bands of their own (no background band); which colour sits in which
## slot is worked out over all of them, as in the whole view.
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
## The slots the view's fields are, in order (every slot when empty).
var presented: PackedInt32Array


func _init(view_id: StringName, view_name: String, cell_size: Vector2i, names: PackedStringArray,
		free_background: bool = true, largest_entry: int = 15, shared: PackedInt32Array = PackedInt32Array()) -> void:
	super(view_id, view_name, cell_size)
	slot_names = names
	background_free = free_background
	largest = largest_entry
	shared_slots = shared


## The same slots, presenting only `slots` as its fields.
func part(view_id: StringName, view_name: String, slots: PackedInt32Array) -> CellSlotsView:
	var made: CellSlotsView = CellSlotsView.new(view_id, view_name, cell, slot_names, background_free, largest,
		shared_slots)
	made.presented = slots
	return made


## The slots the fields are, in order.
func field_slots() -> PackedInt32Array:
	if not presented.is_empty():
		return presented
	var all: PackedInt32Array = PackedInt32Array()
	for slot: int in slot_names.size():
		all.append(slot)
	return all


func fields() -> Array[AttributeField]:
	var made: Array[AttributeField] = []
	for slot: int in field_slots():
		made.append(AttributeField.new(StringName(slot_names[slot].to_snake_case()), slot_names[slot],
			AttributeField.Kind.COLOR, largest))
	return made


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	var slots: PackedInt32Array = slots_of(shown, cell_rect(pixel, shown.size))
	var picked: PackedInt32Array = PackedInt32Array()
	for slot: int in field_slots():
		picked.append(slots[slot])
	return picked


func can_edit(field: int) -> bool:
	var slots: PackedInt32Array = field_slots()
	return field >= 0 and field < slots.size() and not shared_slots.has(slots[field])


func set_value(shown: AttributePicture, pixel: Vector2i, field: int, value: int) -> bool:
	if not can_edit(field):
		return false
	var wanted: PackedInt32Array = PackedInt32Array()
	wanted.resize(field_slots().size())
	wanted.fill(-1)
	wanted[field] = value
	return paint(shown, pixel, wanted)


## `wanted` has one value per field (-1 leaves one).
func paint(shown: AttributePicture, pixel: Vector2i, wanted: PackedInt32Array) -> bool:
	var by_slot: PackedInt32Array = PackedInt32Array()
	by_slot.resize(slot_names.size())
	by_slot.fill(-1)
	var slots: PackedInt32Array = field_slots()
	for field: int in mini(wanted.size(), slots.size()):
		if not shared_slots.has(slots[field]):
			by_slot[slots[field]] = wanted[field]
	return paint_slots(shown, pixel, by_slot)


## As paint(), with one value per slot. The slots take the values; a slot whose
## colour another slot takes (and that is not given one) takes that slot's old
## colour, so the two swap. Then pixels whose colour the cell still holds keep
## it; the others take their slot's new colour, or, when the cell's other pixels
## already show that one, the first new colour no pixels show yet.
func paint_slots(shown: AttributePicture, pixel: Vector2i, wanted: PackedInt32Array) -> bool:
	var place: Rect2i = cell_rect(pixel, shown.size)
	if not place.has_area():
		return false
	var now: PackedInt32Array = slots_of(shown, place)
	var after: PackedInt32Array = now.duplicate()
	for slot: int in mini(wanted.size(), after.size()):
		var value: int = wanted[slot]
		if value < 0 or shared_slots.has(slot) or value == now[slot]:
			continue
		var other: int = now.find(value)
		if other >= 0 and other != slot and not shared_slots.has(other) \
				and (other >= wanted.size() or wanted[other] < 0):
			after[other] = now[slot]
		after[slot] = value
	var counts: PackedInt32Array = shown.counts_in(place)
	# Colours some pixels show and keep: taken.
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(256)
	for index: int in after:
		if index >= 0 and counts[index] > 0:
			taken[index] = 1
	var target: PackedInt32Array = PackedInt32Array()
	for slot: int in now.size():
		var colour: int = now[slot]
		if colour >= 0 and counts[colour] > 0 and taken[colour] == 1:
			target.append(colour)
			continue
		var pick: int = after[slot]
		if pick >= 0 and taken[pick] == 1 and not (colour < 0 or counts[colour] == 0):
			for other: int in after:
				if other >= 0 and taken[other] == 0:
					pick = other
					break
		if pick >= 0 and colour >= 0 and counts[colour] > 0:
			taken[pick] = 1
		target.append(pick)
	var changed: bool = false
	for y: int in range(place.position.y, place.end.y):
		for x: int in range(place.position.x, place.end.x):
			var index: int = shown.index_at(x, y)
			var slot: int = slot_for(index, now, shown.background)
			if slot >= 0 and target[slot] >= 0 and target[slot] != index:
				shown.set_index(x, y, target[slot])
				changed = true
	if shown.cells != null and shown.cells.colors_at(place.position) != after:
		shown.cells.set_colors(shown.cells.cell_at(place.position), after)
		changed = true
	return changed


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var whole: Rect2i = cells_of(area, shown.size)
	var drawn: PackedInt32Array = field_slots()
	var with_background: bool = background_free and presented.is_empty()
	var bands: int = drawn.size() + (1 if with_background else 0)
	var shared: PackedInt32Array = shared_of(shown)
	for top: int in range(whole.position.y, whole.end.y, cell.y):
		for left: int in range(whole.position.x, whole.end.x, cell.x):
			var place: Rect2i = Rect2i(left, top, cell.x, cell.y).intersection(whole)
			var slots: PackedInt32Array = slots_of(shown, place, shared)
			var colours: PackedInt32Array = PackedInt32Array()
			if with_background:
				colours.append(shown.background)
			for slot: int in drawn:
				colours.append(slots[slot] if slots[slot] >= 0 else shown.background)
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
