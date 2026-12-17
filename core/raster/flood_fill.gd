class_name FloodFill
extends RefCounted
## Finds the region a fill (or a select by colour) covers, as row runs.
##
## A pixel matches the start pixel when both are transparent, or both are opaque
## with indices at most `tolerance` apart (0 = the same index). When the start
## pixel's index lies in `run` (first and last index, either order), every index
## of the run matches too: a range gradient fill started on an earlier gradient
## covers all of it, not just the scattered pixels of one index. Contiguous regions
## grow through the four side neighbours with a scanline stack, so each row is
## scanned once per run; global regions take every matching pixel.


## No index run (see region()).
const NO_RUN: Vector2i = Vector2i(-1, -1)


static func region(picture: Image, start: Vector2i, contiguous: bool, tolerance: int = 0,
		run: Vector2i = NO_RUN) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	var size: Vector2i = picture.get_size()
	if not Rect2i(Vector2i.ZERO, size).has_point(start):
		return runs
	var data: PackedByteArray = picture.get_data()
	var at: int = (start.y * size.x + start.x) * 2
	var target_index: int = data[at]
	var target_opaque: bool = data[at + 1] != 0
	var low: int = mini(run.x, run.y)
	var high: int = maxi(run.x, run.y)
	if not target_opaque or run == NO_RUN or target_index < low or target_index > high:
		low = 256
		high = -1
	var matches: Array[PackedByteArray] = _matches(data, size, target_index, data[at + 1], maxi(0, tolerance),
		low, high)
	if contiguous:
		return _contiguous(matches, size, start)
	for y: int in size.y:
		var row: PackedByteArray = matches[y]
		var x: int = row.find(1)
		while x >= 0:
			var past: int = row.find(0, x)
			if past < 0:
				past = size.x
			runs.append(Rect2i(x, y, past - x, 1))
			x = row.find(1, past) if past < size.x else -1
	return runs


## How many pixels the runs cover.
static func area(runs: Array[Rect2i]) -> int:
	var total: int = 0
	for run: Rect2i in runs:
		total += run.get_area()
	return total


## One row of bytes per picture row: 1 where the pixel matches.
## Opaque indices from `low` to `high` match as well (none when low > high).
## A row made only of the start pixel matches whole, compared natively: big fills
## are mostly such rows, and a pixel at a time in GDScript is slow at 1024 × 1024.
## Rows are separate so that searches in them stop at the row's end.
static func _matches(data: PackedByteArray, size: Vector2i, target_index: int, start_coverage: int,
		tolerance: int, low: int, high: int) -> Array[PackedByteArray]:
	var target_opaque: bool = start_coverage != 0
	var same_row: PackedByteArray = PackedByteArray()
	same_row.resize(size.x * 2)
	# The start pixel's index and coverage, repeated.
	for x: int in size.x:
		same_row[x * 2] = target_index
		same_row[x * 2 + 1] = start_coverage
	var ones: PackedByteArray = PackedByteArray()
	ones.resize(size.x)
	ones.fill(1)
	var matches: Array[PackedByteArray] = []
	var row_bytes: int = size.x * 2
	for y: int in size.y:
		if data.slice(y * row_bytes, (y + 1) * row_bytes) == same_row:
			matches.append(ones.duplicate())
			continue
		var row: PackedByteArray = PackedByteArray()
		row.resize(size.x)
		for x: int in size.x:
			var pixel: int = (y * size.x + x) * 2
			var opaque: bool = data[pixel + 1] != 0
			if opaque != target_opaque:
				continue
			var index: int = data[pixel]
			if not opaque or absi(index - target_index) <= tolerance or (index >= low and index <= high):
				row[x] = 1
		matches.append(row)
	return matches


## A run is always a whole stretch of matching pixels in its row, so a stretch is
## marked taken at its first pixel only, and the rows of matches are only read:
## runs and seeds are found with native searches that stop at the row's end.
static func _contiguous(matches: Array[PackedByteArray], size: Vector2i, start: Vector2i) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	# 1 at the first pixel of each stretch already taken.
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(size.x * size.y)
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var cell: Vector2i = stack.pop_back()
		var row: PackedByteArray = matches[cell.y]
		if row[cell.x] == 0:
			continue
		var left: int = row.rfind(0, cell.x) + 1
		if taken[cell.y * size.x + left] != 0:
			continue
		taken[cell.y * size.x + left] = 1
		var right: int = row.find(0, cell.x)
		if right < 0:
			right = size.x
		runs.append(Rect2i(left, cell.y, right - left, 1))
		for next_y: int in [cell.y - 1, cell.y + 1]:
			if next_y < 0 or next_y >= size.y:
				continue
			var next_row: PackedByteArray = matches[next_y]
			# One seed per stretch of matching pixels above and below the run.
			var x: int = next_row.find(1, left)
			while x >= 0 and x < right:
				stack.append(Vector2i(x, next_y))
				x = next_row.find(0, x)
				if x < 0:
					break
				x = next_row.find(1, x)
	return runs
