extends GdUnitTestSuite


func test_bounds_are_clamped_and_ordered() -> void:
	var cycle: CycleRange = CycleRange.create(-5, 300)
	assert_int(cycle.start_index).is_equal(0)
	assert_int(cycle.end_index).is_equal(255)
	cycle.set_bounds(20, 10)
	assert_int(cycle.start_index).is_equal(20)
	assert_int(cycle.end_index).is_equal(20)


func test_moving_the_start_past_the_end_moves_the_end() -> void:
	var cycle: CycleRange = CycleRange.create(10, 20)
	cycle.start_index = 30
	assert_int(cycle.end_index).is_equal(30)
	cycle.end_index = 5
	assert_int(cycle.end_index).is_equal(30)


func test_speed_is_clamped() -> void:
	var cycle: CycleRange = CycleRange.create(0, 3, 0.0)
	assert_float(cycle.speed).is_equal(CycleRange.MIN_SPEED)
	cycle.speed = 100.0
	assert_float(cycle.speed).is_equal(CycleRange.MAX_SPEED)


func test_length_contains_and_overlaps() -> void:
	var cycle: CycleRange = CycleRange.create(16, 31)
	assert_int(cycle.length()).is_equal(16)
	assert_bool(cycle.contains(16)).is_true()
	assert_bool(cycle.contains(31)).is_true()
	assert_bool(cycle.contains(32)).is_false()
	assert_bool(cycle.overlaps(CycleRange.create(31, 40))).is_true()
	assert_bool(cycle.overlaps(CycleRange.create(32, 40))).is_false()


func test_edits_emit_changed_only_when_something_changes() -> void:
	var cycle: CycleRange = CycleRange.create(0, 7)
	var count: Array[int] = [0]
	cycle.changed.connect(func() -> void: count[0] += 1)
	cycle.set_bounds(0, 7)
	cycle.speed = CycleRange.DEFAULT_SPEED
	assert_int(count[0]).is_equal(0)
	cycle.direction = CycleRange.Direction.PING_PONG
	cycle.mode = CycleRange.Mode.SMOOTH
	cycle.active = false
	cycle.end_index = 9
	assert_int(count[0]).is_equal(4)


func test_clone_is_equal_and_independent() -> void:
	var cycle: CycleRange = CycleRange.create(4, 9, 2.5, CycleRange.Direction.REVERSE, CycleRange.Mode.SMOOTH)
	cycle.active = false
	var copy: CycleRange = cycle.clone()
	assert_bool(copy.equals(cycle)).is_true()
	copy.speed = 3.0
	assert_bool(copy.equals(cycle)).is_false()


func test_set_holds_at_most_eight() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	for at: int in CycleRangeSet.MAX_RANGES:
		assert_bool(ranges.add(CycleRange.create(at * 10, at * 10 + 5))).is_true()
	assert_bool(ranges.add(CycleRange.create(100, 110))).is_false()
	assert_int(ranges.count()).is_equal(8)


func test_set_refuses_the_same_range_twice() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	var cycle: CycleRange = CycleRange.create(0, 3)
	assert_bool(ranges.add(cycle)).is_true()
	assert_bool(ranges.add(cycle)).is_false()


func test_set_forwards_range_edits_until_removed() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	var cycle: CycleRange = CycleRange.create(0, 3)
	var count: Array[int] = [0]
	ranges.changed.connect(func() -> void: count[0] += 1)
	ranges.add(cycle)
	cycle.speed = 5.0
	assert_int(count[0]).is_equal(2)
	assert_object(ranges.remove(0)).is_same(cycle)
	cycle.speed = 6.0
	assert_int(count[0]).is_equal(3)


func test_set_moves_ranges() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	var a: CycleRange = CycleRange.create(0, 3)
	var b: CycleRange = CycleRange.create(4, 7)
	ranges.add(a)
	ranges.add(b)
	assert_bool(ranges.move(1, 0)).is_true()
	assert_object(ranges.get_range(0)).is_same(b)
	assert_bool(ranges.move(0, 5)).is_false()


func test_first_overlapping_range_wins() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	ranges.add(CycleRange.create(0, 15))
	ranges.add(CycleRange.create(10, 20))
	ranges.add(CycleRange.create(30, 40))
	assert_bool(ranges.is_shadowed(0)).is_false()
	assert_bool(ranges.is_shadowed(1)).is_true()
	assert_bool(ranges.is_shadowed(2)).is_false()
	ranges.get_range(0).active = false
	assert_bool(ranges.is_shadowed(1)).is_false()
	assert_int(ranges.get_active_ranges().size()).is_equal(2)


func test_set_clone_is_deep() -> void:
	var ranges: CycleRangeSet = CycleRangeSet.new()
	ranges.add(CycleRange.create(0, 15))
	var copy: CycleRangeSet = ranges.clone()
	assert_bool(copy.equals(ranges)).is_true()
	copy.get_range(0).speed = 1.0
	assert_bool(copy.equals(ranges)).is_false()
