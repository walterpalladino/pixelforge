class_name Selection
extends RefCounted
## The editor's selection: a SelectionMask of the document's size, or null when
## nothing is selected (tools then paint anywhere). Kept apart from the session so
## undo steps can hold it without holding the session.
##
## Not saved with the document.

signal changed

## Null for no selection. An empty mask is stored as null.
var mask: SelectionMask:
	get:
		return _mask
	set(value):
		var kept: SelectionMask = value if value != null and not value.is_empty() else null
		if kept == _mask or (kept != null and kept.equals(_mask)):
			return
		_mask = kept
		changed.emit()

var _mask: SelectionMask = null


func has_selection() -> bool:
	return _mask != null


## The selected rectangle, or an empty one.
func bounds() -> Rect2i:
	return _mask.bounds() if _mask != null else Rect2i()


func clear() -> void:
	mask = null
