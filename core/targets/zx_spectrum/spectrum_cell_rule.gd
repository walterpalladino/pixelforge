class_name SpectrumCellRule
extends CellColorsRule
## The ZX Spectrum's attribute cells (M7-06): each 8×8 cell has one ink and one
## paper colour and one BRIGHT bit for both. With the Spectrum palette (entries
## 0-7 normal, 8-15 bright, bits G R B), a cell may show 2 colours, all normal or
## all bright. Black is the same in both halves (0 and 8): it counts as one colour
## and goes with either.


func _init() -> void:
	super(Vector2i(8, 8), 2, false, "Ink and paper")


## Whether entry `index` is black (0, or 8 in the bright half).
static func is_black(index: int) -> bool:
	return index & 7 == 0


static func is_bright(index: int) -> bool:
	return index >= 8


## The colour `index` shows, one number for both blacks.
static func look(index: int) -> int:
	return 0 if is_black(index) else index


## Entry `index` in the bright (or normal) half; black stays as it is.
static func in_half(index: int, bright: bool) -> int:
	if is_black(index):
		return index
	return (index & 7) + (8 if bright else 0)


## A cell's ink and paper come from the same half: normal (0-7) or bright (8-15).
func candidate_sets(usable: int) -> Array[PackedByteArray]:
	var normal: PackedByteArray = PackedByteArray()
	var bright: PackedByteArray = PackedByteArray()
	for index: int in usable:
		if is_bright(index):
			bright.append(index)
		else:
			normal.append(index)
	return [normal, bright]


func cell_problem(indices: PackedByteArray, _background: int) -> String:
	var looks: PackedByteArray = PackedByteArray()
	var normal: bool = false
	var bright: bool = false
	for index: int in indices:
		if not looks.has(look(index)):
			looks.append(look(index))
		if not is_black(index):
			if is_bright(index):
				bright = true
			else:
				normal = true
	if looks.size() > max_colors:
		return "Cell: %d colours, %d allowed." % [looks.size(), max_colors]
	if normal and bright:
		return "Cell: bright and normal mixed."
	return ""


## Each broken cell takes the half (bright or normal) most of its coloured pixels
## show, the other pixels their colour in that half; then it keeps the 2 colours
## most pixels show (ties: the lower entry) and the rest take the nearest kept.
func fix(picture: Image, colors: PackedColorArray, background: int, area: Rect2i) -> int:
	var data: PackedByteArray = picture.get_data()
	var width: int = picture.get_width()
	var fixed: int = 0
	for clash: TargetClash in check(picture, background, area):
		var place: Rect2i = clash.rect
		var counts: PackedInt32Array = PackedInt32Array()
		counts.resize(256)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				counts[TargetRule.index_at(data, width, x, y, background)] += 1
		var bright_pixels: int = 0
		var normal_pixels: int = 0
		for index: int in range(1, 16):
			if is_black(index):
				continue
			if is_bright(index):
				bright_pixels += counts[index]
			else:
				normal_pixels += counts[index]
		var bright: bool = bright_pixels > normal_pixels
		var looks: PackedInt32Array = PackedInt32Array()
		looks.resize(256)
		for index: int in counts.size():
			looks[look(in_half(index, bright))] += counts[index]
		var kept: PackedByteArray = kept_colors(looks, background)
		for y: int in range(place.position.y, place.end.y):
			for x: int in range(place.position.x, place.end.x):
				var index: int = TargetRule.index_at(data, width, x, y, background)
				var moved: int = in_half(index, bright)
				if not kept.has(look(moved)):
					moved = TargetRule.nearest_allowed(moved, kept, colors)
				if moved == index:
					continue
				var at: int = (y * width + x) * 2
				data[at] = moved
				data[at + 1] = IndexImage.OPAQUE
		fixed += 1
	if fixed > 0:
		picture.set_data(width, picture.get_height(), false, IndexImage.FORMAT, data)
	return fixed
