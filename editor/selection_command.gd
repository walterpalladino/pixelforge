class_name SelectionCommand
extends Command
## A change to the selection, with the pixel change that went with it, if any
## (moving, pasting, cutting or flipping selected pixels). Masks are values, so
## the command keeps the ones it was given.

var _selection: Selection
var _before: SelectionMask
var _after: SelectionMask
var _pixels: PixelCommand
var _label: String


## `pixels` may be null for a selection change alone.
func _init(selection: Selection, before: SelectionMask, after: SelectionMask, what: String,
		pixels: PixelCommand = null) -> void:
	_selection = selection
	_before = before
	_after = after
	_pixels = pixels
	_label = what


## Whether undoing or redoing it would change anything.
func changes_anything() -> bool:
	if _pixels != null:
		return true
	if _before == null or _after == null:
		return _before != _after
	return not _before.equals(_after)


func apply() -> void:
	if _pixels != null:
		_pixels.apply()
	_selection.mask = _after


func revert() -> void:
	if _pixels != null:
		_pixels.revert()
	_selection.mask = _before


func weight() -> int:
	var total: int = 64
	for mask: SelectionMask in [_before, _after]:
		if mask != null:
			total += mask.size.x * mask.size.y
	if _pixels != null:
		total += _pixels.weight()
	return total


func label() -> String:
	return _label
