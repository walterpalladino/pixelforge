class_name SpectrumAttributeView
extends CellPairView
## The ZX Spectrum's attributes (M7-08): each 8×8 cell's Ink and Paper (palette
## entries, in the cell's half: 0-7 normal, 8-15 bright), BRIGHT and FLASH, as the
## machine keeps them in its attribute byte. A CellPairView (ink first): the kept
## ink and paper say which colour is which, and give a missing one; without any,
## the paper is the colour most pixels show. Black is the same in both halves
## (one look), and BRIGHT comes from the cell's colours, then the kept ones.

const INK: int = 0
const PAPER: int = 1
const BRIGHT: int = 2
const FLASH: int = 3


func _init(cell_size: Vector2i = Vector2i(8, 8)) -> void:
	super(&"ink_paper", "Ink & Paper", cell_size, "Ink", "Paper")


func fields() -> Array[AttributeField]:
	var made: Array[AttributeField] = super()
	made.append(AttributeField.new(&"bright", "Bright", AttributeField.Kind.FLAG))
	made.append(AttributeField.new(&"flash", "Flash", AttributeField.Kind.FLAG))
	return made


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	return attribute_of(shown, cell_rect(pixel, shown.size))


func can_edit(field: int) -> bool:
	return field >= INK and field <= FLASH


## Ink and paper may be any colour: BRIGHT follows a colour asked for (the ink
## first) unless BRIGHT is asked for too, and moves the other colour to its half.
func paint(shown: AttributePicture, pixel: Vector2i, wanted: PackedInt32Array) -> bool:
	var place: Rect2i = cell_rect(pixel, shown.size)
	if not place.has_area():
		return false
	var now: PackedInt32Array = attribute_of(shown, place)
	var asked: PackedInt32Array = wanted.duplicate()
	var given: int = asked.size()
	asked.resize(4)
	for at: int in range(given, 4):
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
	var changed: bool = repaint(shown, place, now, entry(ink, bright), entry(paper, bright))
	var flash: bool = asked[FLASH] == 1 if asked[FLASH] >= 0 else now[FLASH] == 1
	if shown.cells != null:
		var cells: TargetCells = shown.cells
		var flags: int = cells.flags_at(place.position)
		var new_flags: int = flags | TargetCells.FLAG_FLASH if flash else flags & ~TargetCells.FLAG_FLASH
		if new_flags != flags:
			cells.set_flags(cells.cell_at(place.position), new_flags)
			changed = true
	return changed


## The cell's [ink, paper, bright, flash]: ink and paper as entries in the cell's
## half (-1 when the cell has none: no pixel shows it and none is kept).
func attribute_of(shown: AttributePicture, place: Rect2i) -> PackedInt32Array:
	var entries: PackedInt32Array = shown_entries(shown, place)
	var kept: PackedInt32Array = kept_of(shown, place)
	var pair: PackedInt32Array = resolve(entries, kept)
	# BRIGHT: what the pixels show first, then the kept colours.
	var witnesses: PackedInt32Array = entries.slice(0, 2)
	witnesses.append_array(kept)
	var bright: bool = false
	var known: bool = false
	for index: int in witnesses:
		if not known and index >= 0 and not SpectrumCellRule.is_black(index):
			bright = SpectrumCellRule.is_bright(index)
			known = true
	if not known:
		for index: int in [kept[PAPER], kept[INK]]:
			if not known and index >= 0:
				bright = SpectrumCellRule.is_bright(index)
				known = true
	var flags: int = shown.cells.flags_at(place.position) if shown.cells != null else 0
	return PackedInt32Array([entry(pair[INK], bright), entry(pair[PAPER], bright), 1 if bright else 0,
		1 if flags & TargetCells.FLAG_FLASH != 0 else 0])


func look(index: int) -> int:
	return SpectrumCellRule.look(index)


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
