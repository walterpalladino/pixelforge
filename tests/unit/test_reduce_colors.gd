extends GdUnitTestSuite
## Reduce Colours (L-04): removing N entries, the ones whose loss changes the
## picture least, their pixels taking the closest kept colour; the palette closing
## up with pixels, indices, cycle ranges and blended palettes renumbered.

const COLORS: Array[Color] = [Color.BLACK, Color.RED, Color.GREEN, Color.BLUE, Color.WHITE, Color.RED]


## COLORS; pixels 1, 2, 3 in the first row of the bottom layer (the rest entry 0),
## 4 in a second layer; primary 1, secondary 3.
func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(8, 8), Palette.new(PackedColorArray(COLORS)))
	var bottom: Layer = document.get_layer(0)
	for x: int in 3:
		bottom.set_pixel(x, 0, x + 1)
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	top.set_pixel(7, 7, 4)
	document.primary_index = 1
	document.secondary_index = 3
	return EditorSession.new(document)


## What the picture shows: the colour of every opaque pixel, top layer winning.
func _looks(session: EditorSession) -> Array[Color]:
	var shown: Array[Color] = []
	var document: Document = session.document
	for y: int in document.size.y:
		for x: int in document.size.x:
			var index: int = EyedropperTool.index_at(document, Vector2i(x, y))
			shown.append(Color.TRANSPARENT if index < 0 else document.get_palette().get_color(index))
	return shown


func _counts(values: Array[int]) -> PackedInt32Array:
	var counts: PackedInt32Array = PackedInt32Array(values)
	counts.resize(256)
	return counts


# Choosing what goes --------------------------------------------------------------

func test_unused_repeats_go_first() -> void:
	var into: PackedInt32Array = PaletteOps.reduction(PackedColorArray(COLORS), 1, _counts([50, 5, 5, 5, 5, 0]),
		PackedByteArray())
	assert_array(Array(into)).is_equal([0, 1, 2, 3, 4, 1])


func test_a_common_near_twin_goes_before_a_rare_distinct_colour() -> void:
	var colors: PackedColorArray = [Color.BLACK, Color.WHITE, Color8(128, 128, 128), Color8(130, 130, 130), Color.RED]
	var into: PackedInt32Array = PaletteOps.reduction(colors, 1, _counts([100, 100, 1000, 1000, 3]), PackedByteArray())
	# The later of the two greys merges into the other; the 3 red pixels stay red.
	assert_array(Array(into)).is_equal([0, 1, 2, 2, 4])


func test_kept_entries_stay_but_take_others() -> void:
	var colors: PackedColorArray = [Color.BLACK, Color.WHITE, Color8(128, 128, 128), Color8(130, 130, 130), Color.RED]
	var kept: PackedByteArray = PackedByteArray([0, 0, 1, 1, 0])
	var into: PackedInt32Array = PaletteOps.reduction(colors, 1, _counts([100, 100, 1000, 1000, 3]), kept)
	assert_int(into[2]).is_equal(2)
	assert_int(into[3]).is_equal(3)
	assert_int(PaletteOps.kept_entries(into).size()).is_equal(4)


func test_merges_follow_later_merges_and_the_table_closes_up() -> void:
	# Three near-identical greys: removing two leaves one, both others pointing at it.
	var colors: PackedColorArray = [Color.BLACK, Color8(128, 128, 128), Color8(129, 129, 129), Color8(130, 130, 130)]
	var into: PackedInt32Array = PaletteOps.reduction(colors, 2, _counts([10, 1, 1, 1]), PackedByteArray())
	var kept: PackedInt32Array = PaletteOps.kept_entries(into)
	assert_int(kept.size()).is_equal(2)
	assert_int(kept[0]).is_equal(0)
	# Every grey points straight at the survivor, not at another removed grey.
	for grey: int in [1, 2, 3]:
		assert_int(into[grey]).is_equal(kept[1])
	var table: PackedByteArray = PaletteOps.reduction_table(into)
	assert_array(Array(table.slice(0, 4))).is_equal([0, 1, 1, 1])


func test_usage_counts_opaque_pixels() -> void:
	var picture: Image = IndexImage.create(Vector2i(3, 1))
	picture.set_pixel(0, 0, IndexImage.encode(7, IndexImage.OPAQUE))
	picture.set_pixel(1, 0, IndexImage.encode(7, IndexImage.OPAQUE))
	var counts: PackedInt32Array = PaletteOps.usage([picture])
	assert_int(counts[7]).is_equal(2)


# Through the session -------------------------------------------------------------

func test_reducing_keeps_the_picture_when_only_a_repeat_goes() -> void:
	var session: EditorSession = _session()
	var shown_before: Array[Color] = _looks(session)
	assert_str(session.reduce_palette(1)).is_empty()
	assert_int(session.document.get_palette().size()).is_equal(5)
	assert_array(_looks(session)).is_equal(shown_before)
	assert_int(session.undo_stack.undo_count()).is_equal(1)
	session.undo()
	assert_int(session.document.get_palette().size()).is_equal(6)
	assert_that(session.document.get_palette().get_color(5)).is_equal(Color.RED)


func test_removed_pixels_take_the_closest_kept_colour_and_indices_follow() -> void:
	var session: EditorSession = _session()
	session.document.secondary_index = 4
	assert_str(session.reduce_palette(3)).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_equal(3)
	# Every pixel shows a kept colour, and each changed pixel the kept colour closest to its old one.
	var before_session: EditorSession = _session()
	var shown_before: Array[Color] = _looks(before_session)
	var shown_after: Array[Color] = _looks(session)
	for at: int in shown_before.size():
		if shown_before[at] != shown_after[at]:
			assert_that(shown_after[at]).is_equal(palette.get_color(Oklab.nearest(shown_before[at], palette.get_colors())))
	# The secondary colour (white) follows its pixels.
	assert_that(palette.get_color(session.document.secondary_index)) \
		.is_equal(palette.get_color(session.document.get_layer(1).get_index(7, 7)))
	session.undo()
	assert_array(_looks(session)).is_equal(shown_before)
	assert_int(session.document.secondary_index).is_equal(4)


func test_cycle_ranges_keep_their_entries_and_move_with_them() -> void:
	var session: EditorSession = _session()
	session.document.cycle_ranges.add(CycleRange.create(3, 4))
	var top: Layer = session.document.get_layer(1)
	top.cycle_ranges.add(CycleRange.create(2, 3))
	assert_str(session.reduce_palette(3)).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_int(palette.size()).is_equal(3)
	var shared: CycleRange = session.document.cycle_ranges.get_range(0)
	assert_that(palette.get_color(shared.start_index)).is_equal(Color.BLUE)
	assert_that(palette.get_color(shared.end_index)).is_equal(Color.WHITE)
	var own: CycleRange = top.cycle_ranges.get_range(0)
	assert_that(palette.get_color(own.start_index)).is_equal(Color.GREEN)
	assert_that(palette.get_color(own.end_index)).is_equal(Color.BLUE)
	session.undo()
	assert_int(session.document.cycle_ranges.get_range(0).start_index).is_equal(3)
	assert_int(top.cycle_ranges.get_range(0).start_index).is_equal(2)
	# Entries in ranges cannot go: only 0, 1 and 5 are free here.
	assert_str(session.reduce_palette(4)).contains("Only 3 entries can go")


func test_blended_palettes_of_the_same_size_lose_the_same_entries() -> void:
	var session: EditorSession = _session()
	var night: Palette = Palette.new(PackedColorArray([Color8(0, 0, 10), Color8(10, 0, 0), Color8(0, 10, 0),
		Color8(0, 0, 20), Color8(20, 20, 20), Color8(30, 0, 0)]), "Night")
	session.document.add_palette(night)
	assert_str(session.reduce_palette(1)).is_empty()
	assert_int(night.size()).is_equal(5)
	assert_array(Array(night.get_colors())).is_equal([Color8(0, 0, 10), Color8(10, 0, 0), Color8(0, 10, 0),
		Color8(0, 0, 20), Color8(20, 20, 20)])
	session.undo()
	assert_int(night.size()).is_equal(6)


func test_refusals() -> void:
	var session: EditorSession = _session()
	assert_str(session.reduce_palette(0)).is_not_empty()
	assert_str(session.reduce_palette(5)).contains("at least 2")
	session.document.get_palette().locked = true
	assert_str(session.reduce_palette(1)).is_equal(EditorSession.PROBLEM_LOCKED)
	var c64: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(c64.new_target_document(C64Profile.ID, &"hires", &"screen")).is_empty()
	c64.document.get_palette().locked = false
	assert_str(c64.reduce_palette(1)).contains("fixed")
	var ehb: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(ehb.new_target_document(AmigaProfile.ID, AmigaProfile.EHB, AmigaProfile.PAL)).is_empty()
	assert_str(ehb.reduce_palette(1)).contains("makes some entries")


# The palette editor ----------------------------------------------------------------

func test_the_palette_editor_reduces_and_says_how_many_are_left() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	screen.session.set_document(_session().document)
	screen.run_palette_item(MainScreen.PaletteItem.EDIT)
	var editor: PaletteEditor = screen.palette_editor
	assert_object(editor.find_child("ReduceBy", true, false)).is_not_null()
	assert_object(editor.get_button(&"reduce")).is_not_null()
	assert_bool(editor.reduce_colors(2)).is_true()
	assert_int(screen.session.document.get_palette().size()).is_equal(4)
	assert_str(editor.status).is_equal("Removed 2 entries: 4 left.")
	assert_bool(editor.reduce_colors(9)).is_false()
	editor.hide()
