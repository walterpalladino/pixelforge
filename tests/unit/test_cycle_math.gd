extends GdUnitTestSuite
## Colour cycling maths: offsets per direction, Smooth steps, effective ranges,
## the first-wins rule and loop lengths.

const FORWARD: CycleRange.Direction = CycleRange.Direction.FORWARD
const REVERSE: CycleRange.Direction = CycleRange.Direction.REVERSE
const PING_PONG: CycleRange.Direction = CycleRange.Direction.PING_PONG


func _offsets(cycle: CycleRange, steps: int) -> Array[int]:
	var found: Array[int] = []
	for step: int in steps:
		found.append(CycleMath.compute_offset(cycle, step / cycle.speed))
	return found


func test_forward_offsets_move_colours_up_the_range() -> void:
	var cycle: CycleRange = CycleRange.create(10, 13, 1.0, FORWARD)
	assert_array(_offsets(cycle, 6)).is_equal([0, 3, 2, 1, 0, 3])
	# After one step, pixel 11 shows the colour slot 10 had.
	var one_step: CycleMath.Uniforms = CycleMath.uniforms_at([cycle], 1.0)
	assert_int(CycleMath.shown_index(11, one_step)).is_equal(10)
	assert_int(CycleMath.shown_index(10, one_step)).is_equal(13)
	assert_int(CycleMath.shown_index(9, one_step)).is_equal(9)


func test_reverse_offsets_move_colours_down() -> void:
	var cycle: CycleRange = CycleRange.create(10, 13, 1.0, REVERSE)
	assert_array(_offsets(cycle, 6)).is_equal([0, 1, 2, 3, 0, 1])
	assert_int(CycleMath.shown_index(10, CycleMath.uniforms_at([cycle], 1.0))).is_equal(11)


func test_ping_pong_goes_up_and_back() -> void:
	var cycle: CycleRange = CycleRange.create(0, 3, 1.0, PING_PONG)
	# Positions 0 1 2 3 2 1 0 1: a period of 2 × (4 − 1) = 6 steps.
	assert_array(_offsets(cycle, 8)).is_equal([0, 3, 2, 1, 2, 3, 0, 3])


func test_offsets_follow_speed_and_never_go_back_in_time() -> void:
	var cycle: CycleRange = CycleRange.create(0, 7, 10.0, FORWARD)
	assert_int(CycleMath.compute_offset(cycle, 0.0)).is_equal(0)
	assert_int(CycleMath.compute_offset(cycle, 0.099)).is_equal(0)
	# 0.3 × 10 is 2.9999… in floating point: still step 3.
	assert_int(CycleMath.steps_at(cycle, 0.3)).is_equal(3)
	assert_int(CycleMath.compute_offset(cycle, -5.0)).is_equal(0)
	assert_int(CycleMath.compute_offset(CycleRange.create(5, 5, 10.0), 3.7)).is_equal(0)


func test_smooth_ranges_pass_the_next_step_and_fraction() -> void:
	var smooth: CycleRange = CycleRange.create(0, 3, 2.0, FORWARD, CycleRange.Mode.SMOOTH)
	var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at([smooth], 0.625)
	# 0.625 s × 2 steps/s = 1.25 steps: step 1, a quarter of the way to step 2.
	assert_array(Array(uniforms.offsets)).is_equal([3])
	assert_array(Array(uniforms.next_offsets)).is_equal([2])
	assert_float(uniforms.fractions[0]).is_equal_approx(0.25, 0.0001)
	assert_int(uniforms.weights[0]).is_equal(64)
	var step: CycleRange = CycleRange.create(0, 3, 2.0, FORWARD, CycleRange.Mode.STEP)
	assert_float(CycleMath.uniforms_at([step], 0.625).fractions[0]).is_equal(0.0)
	assert_int(CycleMath.uniforms_at([step], 0.625).next_offsets[0]).is_equal(2)


func test_uniforms_keep_order_and_stop_at_eight() -> void:
	var ranges: Array[CycleRange] = []
	for at: int in 10:
		ranges.append(CycleRange.create(at * 10, at * 10 + 3))
	var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at(ranges, 0.0)
	assert_int(uniforms.count()).is_equal(8)
	assert_array(Array(uniforms.starts)).is_equal([0, 10, 20, 30, 40, 50, 60, 70])
	assert_array(Array(uniforms.ends)).is_equal([3, 13, 23, 33, 43, 53, 63, 73])


func test_effective_ranges_pick_the_layer_or_document_set() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var layer: Layer = document.get_layer(0)
	var own: CycleRange = CycleRange.create(1, 4)
	var off: CycleRange = CycleRange.create(5, 6)
	off.active = false
	layer.cycle_ranges.add(own)
	layer.cycle_ranges.add(off)
	var shared: CycleRange = CycleRange.create(8, 12)
	document.cycle_ranges.add(shared)
	assert_array(CycleMath.effective_ranges(document, layer)).is_equal([own])
	layer.use_document_ranges = true
	assert_array(CycleMath.effective_ranges(document, layer)).is_equal([shared])
	assert_array(CycleMath.effective_ranges(document, layer, false)).is_empty()
	layer.cycling_enabled = false
	assert_array(CycleMath.effective_ranges(document, layer)).is_empty()
	var reference: Layer = document.new_layer("Ref", Layer.Kind.REFERENCE)
	reference.cycle_ranges.add(CycleRange.create(0, 3))
	assert_array(CycleMath.effective_ranges(document, reference)).is_empty()


func test_first_range_wins_where_ranges_overlap() -> void:
	var set: CycleRangeSet = CycleRangeSet.new()
	var first: CycleRange = CycleRange.create(0, 7, 1.0, FORWARD)
	var second: CycleRange = CycleRange.create(4, 11, 1.0, REVERSE)
	var apart: CycleRange = CycleRange.create(20, 23)
	set.add(first)
	set.add(second)
	set.add(apart)
	var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at(set.get_active_ranges(), 1.0)
	# Index 5 is in both: the first (forward, offset 7) decides.
	assert_int(CycleMath.shown_index(5, uniforms)).is_equal(4)
	# Index 9 is only in the second (reverse, offset 1).
	assert_int(CycleMath.shown_index(9, uniforms)).is_equal(10)
	assert_array(Array(CycleMath.shadowed(set))).is_equal([1])
	first.active = false
	assert_bool(CycleMath.shadowed(set).is_empty()).is_true()


func test_loop_lengths() -> void:
	var four: CycleRange = CycleRange.create(0, 3, 1.0, FORWARD)
	var bounce: CycleRange = CycleRange.create(0, 3, 1.0, PING_PONG)
	assert_float(CycleMath.loop_seconds(four)).is_equal(4.0)
	assert_float(CycleMath.loop_seconds(bounce)).is_equal(6.0)
	assert_float(CycleMath.loop_seconds(CycleRange.create(9, 9))).is_equal(0.0)
	var quick: CycleRange = CycleRange.create(0, 3, 12.0)
	var other: CycleRange = CycleRange.create(0, 5, 12.0)
	var loop: CycleMath.LoopLength = CycleMath.loop_length([quick, other])
	# 20 and 30 frames: they line up every 60.
	assert_int(loop.frames).is_equal(60)
	assert_bool(loop.capped).is_false()
	assert_str(loop.warning()).is_empty()
	var long: CycleMath.LoopLength = CycleMath.loop_length([four, bounce])
	# 240 and 360 frames line up at 720: past the 600-frame cap.
	assert_int(long.frames).is_equal(600)
	assert_bool(long.capped).is_true()
	assert_str(long.warning()).contains("600")
	var odd: CycleMath.LoopLength = CycleMath.loop_length([CycleRange.create(0, 2, 7.0)])
	assert_int(odd.frames).is_equal(26)
	assert_bool(odd.rounded).is_true()
	assert_int(CycleMath.loop_length([]).frames).is_equal(1)


func test_ranges_in_use_count_shared_sets_once_and_skip_hidden_layers() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var shared: CycleRange = CycleRange.create(0, 3)
	document.cycle_ranges.add(shared)
	document.get_layer(0).use_document_ranges = true
	var second: Layer = document.new_layer("Two")
	second.use_document_ranges = true
	document.add_layer(second)
	var hidden: Layer = document.new_layer("Hidden")
	hidden.cycle_ranges.add(CycleRange.create(10, 20))
	hidden.visible = false
	document.add_layer(hidden)
	assert_array(CycleMath.ranges_in_use(document)).is_equal([shared])
