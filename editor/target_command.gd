class_name TargetCommand
extends Command
## Makes a document follow another retro target, or none (M7-01). Only the ids
## change: pixels and palettes stay as they are.

var _document: Document
var _before: PackedStringArray
var _after: PackedStringArray


func _init(document: Document, profile_id: StringName, mode_id: StringName, screen_id: StringName) -> void:
	_document = document
	_before = PackedStringArray([document.target_profile, document.target_mode, document.target_screen])
	_after = PackedStringArray([profile_id, mode_id, screen_id])


func apply() -> void:
	_show(_after)


func revert() -> void:
	_show(_before)


func weight() -> int:
	return 64


func label() -> String:
	return "Clear Target" if _after[0].is_empty() else "Set Target"


func _show(ids: PackedStringArray) -> void:
	_document.set_target(StringName(ids[0]), StringName(ids[1]), StringName(ids[2]))
