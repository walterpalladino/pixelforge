class_name RenameLayerCommand
extends Command
## A layer's new name.

var _layer: Layer
var _before: String
var _after: String


func _init(layer: Layer, new_name: String) -> void:
	_layer = layer
	_before = layer.name
	_after = new_name


func apply() -> void:
	_layer.name = _after


func revert() -> void:
	_layer.name = _before


func weight() -> int:
	return 64 + _before.length() + _after.length()


func label() -> String:
	return "Rename Layer"
