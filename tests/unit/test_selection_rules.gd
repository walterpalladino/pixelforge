extends GdUnitTestSuite
## M4-18: the rules behind select by colour, tolerance, mask operations and
## brush transforms, beyond the walk-throughs in test_selection.gd and
## test_custom_brush.gd: edge cases and invariants, some over seeded random data.

const SEED: int = 20261215


func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(16, 16), Palette.grayscale(16))
	return EditorSession.new(document)


## Indices row by row from (0, 0): "." transparent, hex digits are indices.
func _paint(layer: Layer, rows: Array[String]) -> void:
	for y: int in rows.size():
		for x: int in rows[y].length():
			if rows[y][x] != ".":
				layer.set_pixel(x, y, rows[y][x].hex_to_int())


func _mask_rows(mask: SelectionMask, width: int, height: int) -> Array[String]:
	var rows: Array[String] = []
	for y: int in height:
		var row: String = ""
		for x: int in width:
			row += "#" if mask != null and mask.is_selected(x, y) else "."
		rows.append(row)
	return rows


func _select(session: EditorSession, at: Vector2i, contiguous: bool, tolerance: int,
		op: SelectionMask.Op = SelectionMask.Op.REPLACE) -> SelectionMask:
	session.select_by_color(at, contiguous, tolerance, op)
	return session.selection.mask


func _random_mask(random: RandomNumberGenerator, size: Vector2i) -> SelectionMask:
	var mask: SelectionMask = SelectionMask.new(size)
	for y: int in size.y:
		for x: int in size.x:
			mask.set_selected(x, y, random.randf() < 0.4)
	return mask


func _random_stamp(random: RandomNumberGenerator, size: Vector2i) -> BrushStamp:
	var indices: PackedInt32Array = PackedInt32Array()
	for at: int in size.x * size.y:
		indices.append(random.randi_range(0, 15) if random.randf() < 0.6 else IndexImage.EMPTY)
	# At least one opaque pixel, or there is no stamp.
	indices[0] = 1
	return BrushStamp.from_image(IndexImage.from_indices(indices, size))


func _same_stamp(a: BrushStamp, b: BrushStamp) -> bool:
	return a.size == b.size and IndexImage.same(a.to_image(), b.to_image())


# Select by colour and tolerance -------------------------------------------------------

func test_tolerance_reaches_n_index_steps_both_ways() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["0123456789"])
	assert_array(_mask_rows(_select(session, Vector2i(5, 0), false, 2), 10, 1)).is_equal(["...#####.."])
	assert_array(_mask_rows(_select(session, Vector2i(5, 0), false, 0), 10, 1)).is_equal([".....#...."])
	# Clipped at the ends of the palette, not wrapped around.
	assert_array(_mask_rows(_select(session, Vector2i(0, 0), false, 3), 10, 1)).is_equal(["####......"])


func test_transparent_never_matches_index_zero() -> void:
	# Transparent pixels are stored as index 0; they still are not colour 0.
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["0.0.1"])
	assert_array(_mask_rows(_select(session, Vector2i(0, 0), false, 5), 5, 1)).is_equal(["#.#.#"])
	assert_array(_mask_rows(_select(session, Vector2i(1, 0), false, 5), 5, 1)).is_equal([".#.#."])


func test_full_tolerance_takes_every_opaque_pixel_only() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["0f.8", "....", "37.."])
	var mask: SelectionMask = _select(session, Vector2i(0, 0), false, 255)
	assert_array(_mask_rows(mask, 4, 3)).is_equal(["##.#", "....", "##.."])


func test_contiguous_tolerance_stops_at_the_first_pixel_out_of_range() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["2349432"])
	assert_array(_mask_rows(_select(session, Vector2i(0, 0), true, 2), 7, 1)).is_equal(["###...."])
	assert_array(_mask_rows(_select(session, Vector2i(0, 0), false, 2), 7, 1)).is_equal(["###.###"])


func test_contiguous_spreads_through_sides_not_corners() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["1.1", ".1.", "1.1"])
	assert_int(_select(session, Vector2i(1, 1), true, 0).count()).is_equal(1)
	assert_int(_select(session, Vector2i(1, 1), false, 0).count()).is_equal(5)


func test_only_the_active_layer_is_sampled() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["11"])
	session.add_layer()
	_paint(session.get_active_layer(), [".2"])
	# On the top layer (0, 0) is transparent, whatever lies below.
	var mask: SelectionMask = _select(session, Vector2i(0, 0), true, 0)
	assert_bool(mask.is_selected(0, 0)).is_true()
	assert_bool(mask.is_selected(1, 0)).is_false()


func test_select_tool_wraps_clicks_in_tile_mode() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["3"])
	session.tile_mode = true
	session.tools.select(&"select")
	session.press(Vector2i(16, 16), Tool.Ink.PRIMARY)
	session.release(Vector2i(16, 16), Tool.Ink.PRIMARY)
	assert_int(session.selection.mask.count()).is_equal(1)
	assert_bool(session.selection.mask.is_selected(0, 0)).is_true()


func test_clicks_outside_the_canvas_select_nothing_new() -> void:
	var session: EditorSession = _session()
	_paint(session.get_active_layer(), ["5"])
	_select(session, Vector2i(0, 0), true, 0)
	assert_int(_select(session, Vector2i(-3, 2), true, 0, SelectionMask.Op.ADD).count()).is_equal(1)
	assert_object(_select(session, Vector2i(40, 2), true, 0)).is_null()


func test_selection_holder_keeps_null_for_nothing_and_skips_equal_masks() -> void:
	var selection: Selection = Selection.new()
	var heard: Array[int] = [0]
	selection.changed.connect(func() -> void: heard[0] += 1)
	selection.mask = SelectionMask.new(Vector2i(4, 4))
	assert_object(selection.mask).is_null()
	assert_int(heard[0]).is_equal(0)
	selection.mask = SelectionMask.full(Vector2i(4, 4))
	selection.mask = SelectionMask.full(Vector2i(4, 4))
	assert_int(heard[0]).is_equal(1)
	assert_that(selection.bounds()).is_equal(Rect2i(0, 0, 4, 4))


# Mask operations ------------------------------------------------------------------------

func test_mask_operation_laws_on_random_masks() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED
	var size: Vector2i = Vector2i(13, 9)
	var full: SelectionMask = SelectionMask.full(size)
	var empty: SelectionMask = SelectionMask.new(size)
	for trial: int in 20:
		var a: SelectionMask = _random_mask(random, size)
		var b: SelectionMask = _random_mask(random, size)
		var union: SelectionMask = a.combined(b, SelectionMask.Op.ADD)
		var overlap: SelectionMask = a.combined(b, SelectionMask.Op.INTERSECT)
		assert_int(union.count()).is_equal(a.count() + b.count() - overlap.count())
		assert_bool(a.inverted().inverted().equals(a)).is_true()
		assert_int(a.count() + a.inverted().count()).is_equal(size.x * size.y)
		assert_bool(a.combined(a, SelectionMask.Op.ADD).equals(a)).is_true()
		assert_bool(a.combined(a, SelectionMask.Op.SUBTRACT).is_empty()).is_true()
		assert_bool(a.combined(full, SelectionMask.Op.INTERSECT).equals(a)).is_true()
		assert_bool(a.combined(empty, SelectionMask.Op.ADD).equals(a)).is_true()
		# Subtracting is intersecting with the inverse.
		assert_bool(a.combined(b, SelectionMask.Op.SUBTRACT).equals(
			a.combined(b.inverted(), SelectionMask.Op.INTERSECT))).is_true()
		assert_bool(a.combined(b, SelectionMask.Op.REPLACE).equals(b)).is_true()


func test_masks_are_values() -> void:
	var a: SelectionMask = SelectionMask.full(Vector2i(3, 3))
	var b: SelectionMask = SelectionMask.new(Vector2i(3, 3))
	var union: SelectionMask = a.combined(b, SelectionMask.Op.ADD)
	union.set_selected(0, 0, false)
	assert_int(a.count()).is_equal(9)
	b.combined(a, SelectionMask.Op.REPLACE).set_selected(1, 1, false)
	assert_int(a.count()).is_equal(9)
	# A mask of another size leaves the first unchanged.
	assert_bool(a.combined(SelectionMask.new(Vector2i(2, 2)), SelectionMask.Op.SUBTRACT).equals(a)).is_true()


func test_region_and_place_round_trip_and_bounds_at_the_corners() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED + 1
	var size: Vector2i = Vector2i(11, 7)
	for trial: int in 10:
		var mask: SelectionMask = _random_mask(random, size)
		var bounds: Rect2i = mask.bounds()
		if not bounds.has_area():
			continue
		assert_bool(mask.region(bounds).placed(size, bounds.position).equals(mask)).is_true()
		assert_int(mask.region(bounds).count()).is_equal(mask.count())
	var corners: SelectionMask = SelectionMask.new(size)
	corners.set_selected(0, 0, true)
	corners.set_selected(10, 6, true)
	assert_that(corners.bounds()).is_equal(Rect2i(Vector2i.ZERO, size))
	corners.set_selected(-1, 3, true)
	corners.set_selected(11, 3, true)
	assert_int(corners.count()).is_equal(2)
	assert_bool(corners.is_selected(-1, 0)).is_false()


func test_mask_turns_and_flips_return_home() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED + 2
	var mask: SelectionMask = _random_mask(random, Vector2i(5, 3))
	var turned: SelectionMask = mask
	for quarter: int in 4:
		turned = turned.rotated(true)
	assert_bool(turned.equals(mask)).is_true()
	assert_bool(mask.rotated(true).rotated(false).equals(mask)).is_true()
	assert_bool(mask.flipped(true).flipped(true).equals(mask)).is_true()
	assert_bool(mask.flipped(true).flipped(false).equals(mask.rotated(true).rotated(true))).is_true()
	assert_int(mask.rotated(true).count()).is_equal(mask.count())


func test_from_runs_matches_flood_fill_area() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([1, 1, 2, 1, 2, 1, 1, 1, 2]), Vector2i(3, 3))
	var runs: Array[Rect2i] = FloodFill.region(picture, Vector2i(0, 0), true)
	var mask: SelectionMask = SelectionMask.from_runs(Vector2i(3, 3), runs)
	assert_int(mask.count()).is_equal(FloodFill.area(runs))
	assert_array(_mask_rows(mask, 3, 3)).is_equal(["##.", "#..", "##."])


# Brush transforms ---------------------------------------------------------------------

func test_brush_turns_and_flips_return_home() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED + 3
	for trial: int in 10:
		var stamp: BrushStamp = _random_stamp(random, Vector2i(random.randi_range(1, 6), random.randi_range(1, 6)))
		var turned: BrushStamp = stamp
		for quarter: int in 4:
			turned = turned.rotated(true)
		assert_bool(_same_stamp(turned, stamp)).is_true()
		assert_bool(_same_stamp(stamp.rotated(true).rotated(false), stamp)).is_true()
		assert_bool(_same_stamp(stamp.flipped(false).flipped(false), stamp)).is_true()
		assert_bool(_same_stamp(stamp.flipped(true).flipped(false), stamp.rotated(true).rotated(true))).is_true()
		assert_int(stamp.rotated(false).opaque_count()).is_equal(stamp.opaque_count())


func test_halving_undoes_doubling_and_doubling_keeps_holes() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = SEED + 4
	for trial: int in 10:
		var stamp: BrushStamp = _random_stamp(random, Vector2i(random.randi_range(1, 7), random.randi_range(1, 7)))
		var doubled: BrushStamp = stamp.doubled()
		assert_that(doubled.size).is_equal(stamp.size * 2)
		assert_int(doubled.opaque_count()).is_equal(stamp.opaque_count() * 4)
		assert_bool(_same_stamp(doubled.halved(), stamp)).is_true()


func test_halving_rounds_odd_sizes_up_and_double_stops_at_the_limit() -> void:
	# A picture with no opaque pixel is no stamp.
	assert_object(BrushStamp.from_image(IndexImage.create(Vector2i(3, 5)))).is_null()
	var picture: Image = IndexImage.create(Vector2i(3, 5))
	IndexImage.put(picture, 2, 4, 7, IndexImage.OPAQUE)
	var stamp: BrushStamp = BrushStamp.from_image(picture)
	assert_that(stamp.halved().size).is_equal(Vector2i(2, 3))
	assert_int(stamp.halved().indices()[0]).is_equal(7)
	var wide: Image = IndexImage.create(Vector2i((BrushStamp.MAX_SIDE >> 1) + 1, 1))
	IndexImage.put(wide, 0, 0, 1, IndexImage.OPAQUE)
	var big: BrushStamp = BrushStamp.from_image(wide)
	assert_object(big.doubled()).is_same(big)
	var session: EditorSession = _session()
	session.brush.custom = big
	assert_str(session.double_brush()).is_not_empty()


func test_drawn_point_is_the_middle_for_odd_and_even_sizes() -> void:
	var picture: Image = IndexImage.create(Vector2i(4, 3))
	picture.fill(IndexImage.encode(1, IndexImage.OPAQUE))
	var stamp: BrushStamp = BrushStamp.from_image(picture)
	assert_that(stamp.origin()).is_equal(Vector2i(-2, -1))
	# Turning swaps the sides; the drawn point stays in the middle.
	assert_that(stamp.rotated(true).origin()).is_equal(Vector2i(-1, -2))
	assert_bool(stamp.offsets().has(Vector2i.ZERO)).is_true()
	# A full rectangle's outline is its four sides: 2 × (4 + 3) unit edges.
	assert_int(stamp.outline().size()).is_equal(2 * 2 * (4 + 3))


func test_stamp_from_selection_needs_matching_sizes() -> void:
	var picture: Image = IndexImage.from_indices(PackedInt32Array([1, 2]), Vector2i(2, 1))
	assert_object(BrushStamp.from_selection(picture, SelectionMask.full(Vector2i(1, 1)))).is_null()
	assert_object(BrushStamp.from_selection(picture, SelectionMask.new(Vector2i(2, 1)))).is_null()
	assert_int(BrushStamp.from_selection(picture, SelectionMask.full(Vector2i(2, 1))).opaque_count()).is_equal(2)
