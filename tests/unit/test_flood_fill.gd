extends GdUnitTestSuite
## FloodFill (M6-15 made it search rows natively): its regions equal those of a
## plain pixel-by-pixel search on random pictures, contiguous and global.

const SIZE: Vector2i = Vector2i(23, 17)
const PICTURES: int = 40


## A picture of a few indices with some clear pixels, some rows all one pixel.
func _picture(random: RandomNumberGenerator) -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE.x * SIZE.y * 2)
	for y: int in SIZE.y:
		var uniform: bool = random.randf() < 0.3
		var row_index: int = random.randi_range(0, 3)
		var row_coverage: int = 0 if random.randf() < 0.3 else 255
		for x: int in SIZE.x:
			var at: int = (y * SIZE.x + x) * 2
			if uniform:
				data[at] = row_index
				data[at + 1] = row_coverage
			else:
				data[at] = random.randi_range(0, 3)
				data[at + 1] = 0 if random.randf() < 0.2 else 255
	return Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RG8, data)


## The reference: which pixels match, one at a time, then a breadth-first walk.
func _expected(picture: Image, start: Vector2i, contiguous: bool, tolerance: int, run: Vector2i) -> Dictionary[Vector2i, bool]:
	var data: PackedByteArray = picture.get_data()
	var at: int = (start.y * SIZE.x + start.x) * 2
	var index: int = data[at]
	var opaque: bool = data[at + 1] != 0
	var low: int = mini(run.x, run.y)
	var high: int = maxi(run.x, run.y)
	var in_run: bool = opaque and run != FloodFill.NO_RUN and index >= low and index <= high
	var matching: Dictionary[Vector2i, bool] = {}
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var pixel: int = (y * SIZE.x + x) * 2
			var other_opaque: bool = data[pixel + 1] != 0
			if other_opaque != opaque:
				continue
			var other: int = data[pixel]
			if not opaque or absi(other - index) <= tolerance or (in_run and other >= low and other <= high):
				matching[Vector2i(x, y)] = true
	if not contiguous:
		return matching
	var reached: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if matching.has(next) and not reached.has(next):
				reached[next] = true
				queue.append(next)
	return reached


func _covered(runs: Array[Rect2i]) -> Dictionary[Vector2i, bool]:
	var covered: Dictionary[Vector2i, bool] = {}
	for run: Rect2i in runs:
		assert_int(run.size.y).is_equal(1)
		for x: int in range(run.position.x, run.end.x):
			var pixel: Vector2i = Vector2i(x, run.position.y)
			assert_bool(covered.has(pixel)).override_failure_message("%s covered twice" % pixel).is_false()
			covered[pixel] = true
	return covered


func test_regions_match_a_pixel_by_pixel_search() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 15
	for picture_at: int in PICTURES:
		var picture: Image = _picture(random)
		var start: Vector2i = Vector2i(random.randi_range(0, SIZE.x - 1), random.randi_range(0, SIZE.y - 1))
		var tolerance: int = random.randi_range(0, 1)
		var run: Vector2i = Vector2i(1, 2) if random.randf() < 0.3 else FloodFill.NO_RUN
		for contiguous: bool in [true, false]:
			var runs: Array[Rect2i] = FloodFill.region(picture, start, contiguous, tolerance, run)
			var expected: Dictionary[Vector2i, bool] = _expected(picture, start, contiguous, tolerance, run)
			var covered: Dictionary[Vector2i, bool] = _covered(runs)
			assert_int(covered.size()).override_failure_message("picture %d, %s, contiguous %s" \
				% [picture_at, start, contiguous]).is_equal(expected.size())
			for pixel: Vector2i in expected:
				assert_bool(covered.has(pixel)).override_failure_message("picture %d misses %s" \
					% [picture_at, pixel]).is_true()


func test_a_uniform_picture_is_one_run_a_row() -> void:
	var picture: Image = Image.create_empty(64, 48, false, Image.FORMAT_RG8)
	var runs: Array[Rect2i] = FloodFill.region(picture, Vector2i(30, 20), true)
	assert_int(runs.size()).is_equal(48)
	assert_int(FloodFill.area(runs)).is_equal(64 * 48)
	for run: Rect2i in runs:
		assert_int(run.size.x).is_equal(64)
