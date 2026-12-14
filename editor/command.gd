class_name Command
extends RefCounted
## One undoable change: a stroke or an operation. Commands keep references to what
## they change, so apply() and revert() need no arguments.


## Makes the change (again).
func apply() -> void:
	pass


## Takes the change back.
func revert() -> void:
	pass


## Bytes the command keeps in memory, for the undo budget.
func weight() -> int:
	return 0


## What the command did, for menus ("Undo Pencil").
func label() -> String:
	return ""
