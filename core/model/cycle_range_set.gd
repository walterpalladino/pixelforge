class_name CycleRangeSet
extends RefCounted
## Up to eight cycle ranges, in order. Used both by each layer and by the document
## (the document's set matches Deluxe Paint and ILBM). Where ranges overlap, the
## first one wins. Emits `changed` when ranges are added, removed, moved or edited.

signal changed

const MAX_RANGES: int = 8

var _ranges: Array[CycleRange] = []


func count() -> int:
	return _ranges.size()


func is_full() -> bool:
	return _ranges.size() >= MAX_RANGES


func get_range(at: int) -> CycleRange:
	return _ranges[at]


## The ranges, in order. Editing the list does not change the set; editing a range does.
func get_ranges() -> Array[CycleRange]:
	return _ranges.duplicate()


## The ranges that animate, in order.
func get_active_ranges() -> Array[CycleRange]:
	var found: Array[CycleRange] = []
	for cycle: CycleRange in _ranges:
		if cycle.active:
			found.append(cycle)
	return found


func index_of(cycle: CycleRange) -> int:
	return _ranges.find(cycle)


## Whether the range was added: refused when the set is full or already holds it.
## `at` = -1 appends.
func add(cycle: CycleRange, at: int = -1) -> bool:
	if cycle == null or is_full() or _ranges.has(cycle):
		return false
	var place: int = _ranges.size() if at < 0 else mini(at, _ranges.size())
	_ranges.insert(place, cycle)
	cycle.changed.connect(_on_range_changed)
	changed.emit()
	return true


## The range taken out, or null if `at` is out of bounds.
func remove(at: int) -> CycleRange:
	if at < 0 or at >= _ranges.size():
		return null
	var cycle: CycleRange = _ranges[at]
	_ranges.remove_at(at)
	cycle.changed.disconnect(_on_range_changed)
	changed.emit()
	return cycle


func move(from: int, to: int) -> bool:
	if from < 0 or from >= _ranges.size() or to < 0 or to >= _ranges.size():
		return false
	if from != to:
		var cycle: CycleRange = _ranges[from]
		_ranges.remove_at(from)
		_ranges.insert(to, cycle)
		changed.emit()
	return true


func clear() -> void:
	if _ranges.is_empty():
		return
	for cycle: CycleRange in _ranges:
		cycle.changed.disconnect(_on_range_changed)
	_ranges.clear()
	changed.emit()


## Whether an earlier active range overlaps this one, so this one loses there.
## The range editor flags these.
func is_shadowed(at: int) -> bool:
	var cycle: CycleRange = _ranges[at]
	if not cycle.active:
		return false
	for before: int in at:
		if _ranges[before].active and _ranges[before].overlaps(cycle):
			return true
	return false


## Takes copies of another set's ranges, as one change (for undo).
func assign(other: CycleRangeSet) -> void:
	if equals(other):
		return
	for cycle: CycleRange in _ranges:
		cycle.changed.disconnect(_on_range_changed)
	_ranges.clear()
	for cycle: CycleRange in other._ranges:
		var copy: CycleRange = cycle.clone()
		copy.changed.connect(_on_range_changed)
		_ranges.append(copy)
	changed.emit()


## A deep copy, with copies of every range.
func clone() -> CycleRangeSet:
	var copy: CycleRangeSet = CycleRangeSet.new()
	for cycle: CycleRange in _ranges:
		copy.add(cycle.clone())
	return copy


func equals(other: CycleRangeSet) -> bool:
	if other == null or other._ranges.size() != _ranges.size():
		return false
	for at: int in _ranges.size():
		if not _ranges[at].equals(other._ranges[at]):
			return false
	return true


func _on_range_changed() -> void:
	changed.emit()
