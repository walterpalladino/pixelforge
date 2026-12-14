class_name FloodFill
extends RefCounted
## Finds the region a fill (or a select by colour) covers, as row runs.
##
## A pixel matches the start pixel when both are transparent, or both are opaque
## with indices at most `tolerance` apart (0 = the same index). Contiguous regions
## grow through the four side neighbours with a scanline stack, so each row is
## scanned once per run; global regions take every matching pixel.


static func region(picture: Image, start: Vector2i, contiguous: bool, tolerance: int = 0) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	var size: Vector2i = picture.get_size()
	if not Rect2i(Vector2i.ZERO, size).has_point(start):
		return runs
	var data: PackedByteArray = picture.get_data()
	var at: int = (start.y * size.x + start.x) * 2
	var target_index: int = data[at]
	var target_opaque: bool = data[at + 1] != 0
	var matches: PackedByteArray = _matches(data, target_index, target_opaque, maxi(0, tolerance))
	if contiguous:
		return _contiguous(matches, size, start)
	for y: int in size.y:
		var x: int = 0
		while x < size.x:
			if matches[y * size.x + x] == 0:
				x += 1
				continue
			var first: int = x
			while x < size.x and matches[y * size.x + x] != 0:
				x += 1
			runs.append(Rect2i(first, y, x - first, 1))
	return runs


## How many pixels the runs cover.
static func area(runs: Array[Rect2i]) -> int:
	var total: int = 0
	for run: Rect2i in runs:
		total += run.get_area()
	return total


## One byte per pixel: 1 where the pixel matches.
static func _matches(data: PackedByteArray, target_index: int, target_opaque: bool, tolerance: int) -> PackedByteArray:
	var matches: PackedByteArray = PackedByteArray()
	@warning_ignore("integer_division")
	matches.resize(data.size() / 2)
	for pixel: int in matches.size():
		var opaque: bool = data[pixel * 2 + 1] != 0
		if opaque != target_opaque:
			continue
		if not opaque or absi(data[pixel * 2] - target_index) <= tolerance:
			matches[pixel] = 1
	return matches


static func _contiguous(matches: PackedByteArray, size: Vector2i, start: Vector2i) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	# Marks pixels already put in a run.
	var done: PackedByteArray = PackedByteArray()
	done.resize(matches.size())
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var cell: Vector2i = stack.pop_back()
		var row: int = cell.y * size.x
		if matches[row + cell.x] == 0 or done[row + cell.x] != 0:
			continue
		var left: int = cell.x
		while left > 0 and matches[row + left - 1] != 0 and done[row + left - 1] == 0:
			left -= 1
		var right: int = cell.x
		while right < size.x - 1 and matches[row + right + 1] != 0 and done[row + right + 1] == 0:
			right += 1
		for x: int in range(left, right + 1):
			done[row + x] = 1
		runs.append(Rect2i(left, cell.y, right - left + 1, 1))
		for next_y: int in [cell.y - 1, cell.y + 1]:
			if next_y < 0 or next_y >= size.y:
				continue
			var next_row: int = next_y * size.x
			var x: int = left
			# One seed per stretch of matching pixels above and below the run.
			while x <= right:
				if matches[next_row + x] != 0 and done[next_row + x] == 0:
					stack.append(Vector2i(x, next_y))
					while x <= right and matches[next_row + x] != 0:
						x += 1
				x += 1
	return runs
