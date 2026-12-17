class_name TargetFlagsCommand
extends Command
## Changes the target's per-cell flags (M7-07), such as the ZX Spectrum's FLASH.

var _document: Document
var _cell_before: Vector2i
var _before: PackedByteArray
var _cell_after: Vector2i
var _after: PackedByteArray
var _label: String


func _init(document: Document, cell: Vector2i, flags: PackedByteArray, what: String) -> void:
	_document = document
	_cell_before = document.target_flag_cell
	_before = document.target_flags
	_cell_after = cell
	_after = flags
	_label = what


func apply() -> void:
	_document.set_target_flags(_cell_after, _after)


func revert() -> void:
	_document.set_target_flags(_cell_before, _before)


func weight() -> int:
	return 64 + _before.size() + _after.size()


func label() -> String:
	return _label
