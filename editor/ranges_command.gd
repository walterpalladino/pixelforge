class_name RangesCommand
extends Command
## A change to one set of cycle ranges (a layer's own or the document's): adding,
## removing, moving or editing ranges. Keeps copies of the whole set from before
## and after; a set holds at most eight small ranges.

var _set: CycleRangeSet
var _before: CycleRangeSet
var _after: CycleRangeSet
var _label: String


## `before` is the set the change starts from (a copy of `ranges` as it is now when
## null: for edits already shown live, pass a copy from before them).
func _init(ranges: CycleRangeSet, after: CycleRangeSet, what: String, before: CycleRangeSet = null) -> void:
	_set = ranges
	_before = before.clone() if before != null else ranges.clone()
	_after = after.clone()
	_label = what


func changes_anything() -> bool:
	return not _before.equals(_after)


func apply() -> void:
	_set.assign(_after)


func revert() -> void:
	_set.assign(_before)


func weight() -> int:
	return 128 + (_before.count() + _after.count()) * 64


func label() -> String:
	return _label
