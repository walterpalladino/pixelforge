class_name UndoStack
extends RefCounted
## Undo and redo, within a memory budget: past it, the oldest steps are forgotten
## (the latest is always kept). Knows whether undo or redo has returned the
## document to its saved state, and tells the document so.

signal changed

const DEFAULT_BUDGET: int = 256 * 1024 * 1024
const UNREACHABLE: int = -1

## Bytes that undo steps may use in all.
var budget: int = DEFAULT_BUDGET:
	set(value):
		budget = maxi(0, value)
		_trim()

var _document: Document
var _done: Array[Command] = []
var _undone: Array[Command] = []
var _weight: int = 0
## How many commands were done when the document was saved, or UNREACHABLE.
var _saved_at: int = 0


func _init(document: Document) -> void:
	_document = document


## Applies a command and records it.
func push(command: Command) -> void:
	command.apply()
	record(command)


## Records a command whose change has already been made, such as a stroke that
## painted while the mouse moved.
func record(command: Command) -> void:
	if _saved_at > _done.size():
		# The saved state was among the redo steps, which are now gone.
		_saved_at = UNREACHABLE
	_undone.clear()
	_done.append(command)
	_weight += command.weight()
	_trim()
	changed.emit()


## The command undone, or null.
func undo() -> Command:
	if _done.is_empty():
		return null
	var command: Command = _done.pop_back()
	command.revert()
	_weight -= command.weight()
	_undone.append(command)
	_sync_document()
	changed.emit()
	return command


## The command redone, or null.
func redo() -> Command:
	if _undone.is_empty():
		return null
	var command: Command = _undone.pop_back()
	command.apply()
	_weight += command.weight()
	_done.append(command)
	_sync_document()
	changed.emit()
	return command


func can_undo() -> bool:
	return not _done.is_empty()


func can_redo() -> bool:
	return not _undone.is_empty()


func undo_label() -> String:
	return _done[-1].label() if can_undo() else ""


func redo_label() -> String:
	return _undone[-1].label() if can_redo() else ""


func undo_count() -> int:
	return _done.size()


## Bytes held by the undo steps.
func weight() -> int:
	return _weight


func clear() -> void:
	_done.clear()
	_undone.clear()
	_weight = 0
	_saved_at = UNREACHABLE if _document.dirty else 0
	changed.emit()


## Call after saving: undoing or redoing back to here makes the document clean.
func mark_saved() -> void:
	_saved_at = _done.size()


func _trim() -> void:
	while _weight > budget and _done.size() > 1:
		var forgotten: Command = _done.pop_front()
		_weight -= forgotten.weight()
		_saved_at = UNREACHABLE if _saved_at <= 0 else _saved_at - 1


func _sync_document() -> void:
	if _saved_at == _done.size():
		_document.mark_saved(_document.file_path)
	else:
		_document.mark_dirty()
