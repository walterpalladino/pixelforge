class_name TargetCells
extends RefCounted
## What a retro target keeps per attribute cell besides the pixels (M7-07,
## M7-08): flags (FLAG_FLASH, the ZX Spectrum's FLASH) and the cell's colours in
## the machine's order (the Spectrum's ink and paper). The pixels decide which
## colours show; the stored colours name which is which, and keep a colour no
## pixel shows (the ink of a cell all paper), as the machine does.
##
## One byte of flags and `per_cell` colour bytes per cell, row by row over a grid
## of `cell` pixels covering the canvas (a last, partial cell counts). A colour of
## NO_COLOR is none kept. Documents hold a copy (Document.target_cells).

const FLAG_FLASH: int = 1
const NO_COLOR: int = 255

var cell: Vector2i:
	get:
		return _cell
## Columns and rows of cells.
var grid: Vector2i:
	get:
		return _grid
var per_cell: int:
	get:
		return _per_cell
var flags: PackedByteArray:
	get:
		return _flags
var colors: PackedByteArray:
	get:
		return _colors

var _cell: Vector2i = Vector2i.ONE
var _grid: Vector2i = Vector2i.ZERO
var _per_cell: int = 0
var _flags: PackedByteArray = PackedByteArray()
var _colors: PackedByteArray = PackedByteArray()


## Cells of `cell_size` pixels over a canvas of `canvas` pixels, with no flags and
## no colours kept.
static func make(canvas: Vector2i, cell_size: Vector2i, colors_per_cell: int) -> TargetCells:
	var made: TargetCells = TargetCells.new()
	made._cell = Vector2i(maxi(1, cell_size.x), maxi(1, cell_size.y))
	made._grid = grid_of(canvas, made._cell)
	made._per_cell = maxi(0, colors_per_cell)
	made._flags.resize(made._grid.x * made._grid.y)
	made._colors.resize(made._grid.x * made._grid.y * made._per_cell)
	made._colors.fill(NO_COLOR)
	return made


## Cells read back (from a file): null when the byte counts do not fit the grid.
static func of(canvas: Vector2i, cell_size: Vector2i, cell_flags: PackedByteArray,
		cell_colors: PackedByteArray) -> TargetCells:
	if cell_size.x <= 0 or cell_size.y <= 0:
		return null
	var count: int = grid_of(canvas, cell_size).x * grid_of(canvas, cell_size).y
	if count == 0 or cell_flags.size() != count or cell_colors.size() % count != 0:
		return null
	var made: TargetCells = make(canvas, cell_size, floori(float(cell_colors.size()) / count))
	made._flags = cell_flags.duplicate()
	made._colors = cell_colors.duplicate()
	return made


## The columns and rows of cells of `cell_size` over `canvas` pixels.
static func grid_of(canvas: Vector2i, cell_size: Vector2i) -> Vector2i:
	if cell_size.x <= 0 or cell_size.y <= 0:
		return Vector2i.ZERO
	return Vector2i(ceili(float(canvas.x) / cell_size.x), ceili(float(canvas.y) / cell_size.y))


func copy() -> TargetCells:
	var made: TargetCells = TargetCells.new()
	made._cell = _cell
	made._grid = _grid
	made._per_cell = _per_cell
	made._flags = _flags.duplicate()
	made._colors = _colors.duplicate()
	return made


func equals(other: TargetCells) -> bool:
	return other != null and other._cell == _cell and other._grid == _grid and other._per_cell == _per_cell \
		and other._flags == _flags and other._colors == _colors


## The pixels of the cells that differ from `other`'s (their bounds), all of
## `canvas` when the grids differ; empty when nothing differs.
func changed_area(other: TargetCells, canvas: Vector2i) -> Rect2i:
	if other == null or other._cell != _cell or other._grid != _grid or other._per_cell != _per_cell:
		return Rect2i(Vector2i.ZERO, canvas)
	var area: Rect2i = Rect2i()
	for number: int in _flags.size():
		var same: bool = _flags[number] == other._flags[number]
		for slot: int in _per_cell:
			same = same and _colors[number * _per_cell + slot] == other._colors[number * _per_cell + slot]
		if not same:
			var place: Rect2i = Rect2i(Vector2i(number % _grid.x, floori(float(number) / _grid.x)) * _cell, _cell)
			area = place if not area.has_area() else area.merge(place)
	return area.intersection(Rect2i(Vector2i.ZERO, canvas))


## Whether nothing is kept: no flags, no colours.
func is_empty() -> bool:
	return _flags.count(0) == _flags.size() and _colors.count(NO_COLOR) == _colors.size()


## Whether these cells cover a canvas of `canvas` pixels.
func fits(canvas: Vector2i) -> bool:
	return grid_of(canvas, _cell) == _grid


## The number of the cell holding `pixel`, or -1 outside the grid.
func cell_at(pixel: Vector2i) -> int:
	if pixel.x < 0 or pixel.y < 0:
		return -1
	var column: int = floori(float(pixel.x) / _cell.x)
	var row: int = floori(float(pixel.y) / _cell.y)
	if column >= _grid.x or row >= _grid.y:
		return -1
	return row * _grid.x + column


## The cells `area` touches, as columns and rows (empty outside).
func cells_in(area: Rect2i) -> Rect2i:
	var inside: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, _grid * _cell))
	if not inside.has_area():
		return Rect2i()
	var first: Vector2i = Vector2i(floori(float(inside.position.x) / _cell.x), floori(float(inside.position.y) / _cell.y))
	var last: Vector2i = Vector2i(floori(float(inside.end.x - 1) / _cell.x), floori(float(inside.end.y - 1) / _cell.y))
	return Rect2i(first, last - first + Vector2i.ONE)


func flags_at(pixel: Vector2i) -> int:
	var at: int = cell_at(pixel)
	return _flags[at] if at >= 0 else 0


## The colours kept for the cell holding `pixel`, -1 for none.
func colors_at(pixel: Vector2i) -> PackedInt32Array:
	var shown: PackedInt32Array = PackedInt32Array()
	var at: int = cell_at(pixel)
	for slot: int in _per_cell:
		var color: int = _colors[at * _per_cell + slot] if at >= 0 else NO_COLOR
		shown.append(-1 if color == NO_COLOR else color)
	return shown


func set_flags(cell_number: int, value: int) -> void:
	_flags[cell_number] = value & 0xFF


## Keeps `cell_colors` (-1 for none) for cell number `cell_number`.
func set_colors(cell_number: int, cell_colors: PackedInt32Array) -> void:
	for slot: int in mini(_per_cell, cell_colors.size()):
		var color: int = cell_colors[slot]
		_colors[cell_number * _per_cell + slot] = NO_COLOR if color < 0 or color >= NO_COLOR else color


## The cells as they are after the canvas turns, given how one picture of one
## pixel per cell turns (flip_x(), rotate_90()...); `swaps_axes` for rotations.
## Null when cells do not tile `canvas` exactly, so they would not line up.
func turned(canvas: Vector2i, turn: Callable, swaps_axes: bool) -> TargetCells:
	if canvas.x % _cell.x != 0 or canvas.y % _cell.y != 0:
		return null
	var planes: Array[PackedByteArray] = [_flags]
	for slot: int in _per_cell:
		var plane: PackedByteArray = PackedByteArray()
		plane.resize(_grid.x * _grid.y)
		for at: int in plane.size():
			plane[at] = _colors[at * _per_cell + slot]
		planes.append(plane)
	var turned_planes: Array[PackedByteArray] = []
	for plane: PackedByteArray in planes:
		var picture: Image = Image.create_from_data(_grid.x, _grid.y, false, Image.FORMAT_L8, plane)
		turn.call(picture)
		turned_planes.append(picture.get_data())
	var cell_size: Vector2i = Vector2i(_cell.y, _cell.x) if swaps_axes else _cell
	var turned_canvas: Vector2i = Vector2i(canvas.y, canvas.x) if swaps_axes else canvas
	var made: TargetCells = make(turned_canvas, cell_size, _per_cell)
	made._flags = turned_planes[0]
	for slot: int in _per_cell:
		for at: int in turned_planes[slot + 1].size():
			made._colors[at * _per_cell + slot] = turned_planes[slot + 1][at]
	return made
