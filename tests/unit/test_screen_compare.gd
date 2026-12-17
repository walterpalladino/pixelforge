extends GdUnitTestSuite
## M7-14: the comparison the emulator checks share (tools/screen_compare.gd),
## on made-up screenshots, so it is tested without an emulator.

const SIZE: Vector2i = Vector2i(16, 8)
const WINDOW: Vector2i = Vector2i(5, 3)

var _colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.RED, Color.GREEN, Color.BLUE, Color.BLACK])
var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("screen_compare")


## Entries 0-3 in stripes; entry 4 has entry 0's colour.
func _expected() -> PackedInt32Array:
	var entries: PackedInt32Array = PackedInt32Array()
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			entries.append((x + y * 3) % 4)
	return entries


## A screenshot with the picture at `at`, `border` around it, colours a little off.
func _shot(entries: PackedInt32Array, at: Vector2i, border: Color = Color.WHITE) -> Image:
	var shot: Image = Image.create_empty(30, 20, false, Image.FORMAT_RGB8)
	shot.fill(border)
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var color: Color = _colors[entries[y * SIZE.x + x]]
			shot.set_pixel(at.x + x, at.y + y, color.lerp(Color.GRAY, 0.1))
	return shot


func _compare(shot: Image, expected: PackedInt32Array, border: int = -1,
		either: PackedInt32Array = PackedInt32Array()) -> String:
	var compare: ScreenCompare = ScreenCompare.new(_colors, WINDOW)
	compare.search = 3
	return compare.compare(shot, expected, SIZE, border, ProjectSettings.globalize_path(_folder.path_join("diff.png")),
		either)


func test_the_same_picture_matches() -> void:
	assert_str(_compare(_shot(_expected(), WINDOW), _expected())).is_equal("ok: 128 pixels match")
	# Entries of the same colour are one.
	var other_black: PackedInt32Array = _expected()
	for at: int in other_black.size():
		if other_black[at] == 0:
			other_black[at] = 4
	assert_str(_compare(_shot(_expected(), WINDOW), other_black)).starts_with("ok")


func test_a_difference_is_found_and_drawn() -> void:
	var damaged: PackedInt32Array = _expected()
	damaged[2 * SIZE.x + 7] = 3 if damaged[2 * SIZE.x + 7] != 3 else 1
	var result: String = _compare(_shot(damaged, WINDOW), _expected())
	assert_str(result).starts_with("FAILED: 1 of 128 pixels differ first at 7, 2")
	var diff: Image = Image.load_from_file(ProjectSettings.globalize_path(_folder.path_join("diff.png")))
	assert_object(diff.get_pixel(7, 2)).is_equal(Color.RED)


func test_the_window_is_searched_only_when_mostly_wrong() -> void:
	var moved: Vector2i = WINDOW + Vector2i(2, -1)
	assert_str(_compare(_shot(_expected(), moved), _expected())).is_equal("ok: 128 pixels match (window at 7, 2)")
	# A small difference at the right place is reported there, even if a shifted
	# window of the repeating stripes would match better.
	var damaged: PackedInt32Array = _expected()
	damaged[0] = 2
	assert_str(_compare(_shot(damaged, WINDOW), _expected())).starts_with("FAILED: 1 of 128")


func test_a_second_choice_and_the_border() -> void:
	var expected: PackedInt32Array = _expected()
	var flashed: PackedInt32Array = expected.duplicate()
	var shown: PackedInt32Array = expected.duplicate()
	flashed[5] = 3 if expected[5] != 3 else 1
	shown[5] = flashed[5]
	assert_str(_compare(_shot(shown, WINDOW), expected, -1, flashed)).starts_with("ok")
	assert_str(_compare(_shot(shown, WINDOW), expected)).starts_with("FAILED")
	assert_str(_compare(_shot(expected, WINDOW, Color.BLUE), expected, 3)).starts_with("ok")
	assert_str(_compare(_shot(expected, WINDOW, Color.BLUE), expected, 1)).contains("border 3 instead of 1")


func test_the_palette_report() -> void:
	var compare: ScreenCompare = ScreenCompare.new(_colors, WINDOW)
	compare.compare(_shot(_expected(), WINDOW), _expected(), SIZE, -1,
		ProjectSettings.globalize_path(_folder.path_join("diff.png")))
	var lines: PackedStringArray = compare.palette_report("Emulator", "Test")
	assert_str(lines[0]).is_equal("Colours seen: 4.")
	assert_str(lines[1]).contains("draws these differently")
