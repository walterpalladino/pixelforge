class_name SelectionMask
extends RefCounted
## A 1-bit selection: one byte per pixel, 1 where the pixel is selected and 0
## where it is not. Masks are values: every operation returns a new mask and
## leaves its operands alone, so undo steps can keep the masks they were given.
##
## An empty mask (nothing selected) is a valid mask; the editor treats "no
## selection" as null rather than as an empty mask.

## How a new region combines with the selection already there: REPLACE drops the
## old selection, ADD unites, SUBTRACT removes and INTERSECT keeps the overlap.
enum Op { REPLACE, ADD, SUBTRACT, INTERSECT }

var size: Vector2i:
	get:
		return _size

var _size: Vector2i
var _bits: PackedByteArray = PackedByteArray()


## An empty mask of `mask_size`.
func _init(mask_size: Vector2i = Vector2i.ONE) -> void:
	_size = mask_size.max(Vector2i.ZERO)
	_bits.resize(_size.x * _size.y)


## Every pixel selected.
static func full(mask_size: Vector2i) -> SelectionMask:
	var mask: SelectionMask = SelectionMask.new(mask_size)
	mask._bits.fill(1)
	return mask


## The pixels the row runs cover (as FloodFill.region() returns them).
static func from_runs(mask_size: Vector2i, runs: Array[Rect2i]) -> SelectionMask:
	var mask: SelectionMask = SelectionMask.new(mask_size)
	for run: Rect2i in runs:
		mask._fill(run, 1)
	return mask


## One byte per pixel, row by row: anything but 0 is selected.
static func from_bits(mask_size: Vector2i, bits: PackedByteArray) -> SelectionMask:
	var mask: SelectionMask = SelectionMask.new(mask_size)
	for at: int in mini(bits.size(), mask._bits.size()):
		mask._bits[at] = 1 if bits[at] != 0 else 0
	return mask


## A copy of the bytes, 0 or 1 per pixel, row by row.
func get_bits() -> PackedByteArray:
	return _bits.duplicate()


## False outside the mask.
func is_selected(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < _size.x and y < _size.y and _bits[y * _size.x + x] != 0


func set_selected(x: int, y: int, on: bool) -> void:
	if x >= 0 and y >= 0 and x < _size.x and y < _size.y:
		_bits[y * _size.x + x] = 1 if on else 0


## Selects (or deselects) a rectangle, clipped to the mask.
func select_rect(rect: Rect2i, on: bool = true) -> void:
	_fill(rect, 1 if on else 0)


func is_empty() -> bool:
	return _bits.find(1) < 0


## How many pixels are selected.
func count() -> int:
	return _bits.count(1)


## The smallest rectangle holding every selected pixel; empty when none is.
func bounds() -> Rect2i:
	var first_row: int = -1
	var last_row: int = -1
	var left: int = _size.x
	var right: int = -1
	for y: int in _size.y:
		var row: PackedByteArray = _bits.slice(y * _size.x, (y + 1) * _size.x)
		var found: int = row.find(1)
		if found < 0:
			continue
		if first_row < 0:
			first_row = y
		last_row = y
		left = mini(left, found)
		right = maxi(right, row.rfind(1))
	if first_row < 0:
		return Rect2i()
	return Rect2i(left, first_row, right - left + 1, last_row - first_row + 1)


func clone() -> SelectionMask:
	var copy: SelectionMask = SelectionMask.new(_size)
	copy._bits = _bits.duplicate()
	return copy


func equals(other: SelectionMask) -> bool:
	return other != null and other._size == _size and other._bits == _bits


## `other` combined with this mask by `op`. Both must be the same size; a mask
## of another size gives a copy of this one.
func combined(other: SelectionMask, op: Op) -> SelectionMask:
	if op == Op.REPLACE:
		return other.clone()
	var result: SelectionMask = clone()
	if other._size != _size:
		return result
	var theirs: PackedByteArray = other._bits
	for at: int in result._bits.size():
		match op:
			Op.ADD:
				result._bits[at] = result._bits[at] | theirs[at]
			Op.SUBTRACT:
				result._bits[at] = result._bits[at] & (1 - theirs[at])
			Op.INTERSECT:
				result._bits[at] = result._bits[at] & theirs[at]
	return result


## Every pixel flipped: selected becomes unselected and the other way round.
func inverted() -> SelectionMask:
	var result: SelectionMask = SelectionMask.new(_size)
	for at: int in _bits.size():
		result._bits[at] = 1 - _bits[at]
	return result


## The part inside `rect`, as a mask of the rectangle's size. Parts of the
## rectangle outside this mask are unselected.
func region(rect: Rect2i) -> SelectionMask:
	var result: SelectionMask = SelectionMask.new(rect.size)
	result._blit(self, Rect2i(rect.position, rect.size), Vector2i.ZERO)
	return result


## This mask put on an empty mask of `canvas_size` with its top-left corner at
## `at`; what falls outside is cut off.
func placed(canvas_size: Vector2i, at: Vector2i) -> SelectionMask:
	var result: SelectionMask = SelectionMask.new(canvas_size)
	result._blit(self, Rect2i(Vector2i.ZERO, _size), at)
	return result


## Mirrored left to right (horizontal) or top to bottom.
func flipped(horizontal: bool) -> SelectionMask:
	if _bits.is_empty():
		return clone()
	var picture: Image = _to_image()
	if horizontal:
		picture.flip_x()
	else:
		picture.flip_y()
	return SelectionMask._from_image(picture)


## Turned a quarter: the width and height swap.
func rotated(clockwise: bool) -> SelectionMask:
	if _bits.is_empty():
		return SelectionMask.new(Vector2i(_size.y, _size.x))
	var picture: Image = _to_image()
	picture.rotate_90(CLOCKWISE if clockwise else COUNTERCLOCKWISE)
	return SelectionMask._from_image(picture)


func _fill(rect: Rect2i, value: int) -> void:
	var inside: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, _size))
	for y: int in range(inside.position.y, inside.end.y):
		var row: int = y * _size.x
		for x: int in range(inside.position.x, inside.end.x):
			_bits[row + x] = value


## Copies `source_rect` of `source` to `at` in this mask, clipped on both sides.
func _blit(source: SelectionMask, source_rect: Rect2i, at: Vector2i) -> void:
	var from: Rect2i = source_rect.intersection(Rect2i(Vector2i.ZERO, source._size))
	var shift: Vector2i = at - source_rect.position
	var to: Rect2i = Rect2i(from.position + shift, from.size).intersection(Rect2i(Vector2i.ZERO, _size))
	for y: int in range(to.position.y, to.end.y):
		var source_row: int = (y - shift.y) * source._size.x - shift.x
		var row: int = y * _size.x
		for x: int in range(to.position.x, to.end.x):
			_bits[row + x] = source._bits[source_row + x]


## Callers check for a mask with no pixels first: an Image needs at least one.
func _to_image() -> Image:
	return Image.create_from_data(_size.x, _size.y, false, Image.FORMAT_L8, _bits)


static func _from_image(picture: Image) -> SelectionMask:
	var mask: SelectionMask = SelectionMask.new(picture.get_size())
	mask._bits = picture.get_data()
	return mask
