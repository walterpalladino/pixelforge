class_name TargetCellsCommand
extends Command
## Changes what the target keeps per cell (M7-07, M7-08): the ZX Spectrum's
## FLASH, ink and paper. Pixels changed with it go in a CommandGroup beside it.

var _document: Document
var _before: TargetCells
var _after: TargetCells
var _label: String


func _init(document: Document, cells: TargetCells, what: String) -> void:
	_document = document
	_before = document.target_cells
	_after = cells.copy() if cells != null else null
	_label = what


## A change already made: the cells went from `before` to `after`.
static func between(document: Document, before: TargetCells, after: TargetCells, what: String) -> TargetCellsCommand:
	var made: TargetCellsCommand = TargetCellsCommand.new(document, after, what)
	made._before = before.copy() if before != null else null
	return made


func apply() -> void:
	_document.set_target_cells(_after)


func revert() -> void:
	_document.set_target_cells(_before)


func weight() -> int:
	var bytes: int = 64
	for cells: TargetCells in [_before, _after]:
		if cells != null:
			bytes += cells.flags.size() + cells.colors.size()
	return bytes


func label() -> String:
	return _label
