class_name ToolOption
extends RefCounted
## One setting of a tool, described so the options panel can show a control for it
## without knowing the tool. The value lives in a property of `target` (the tool or
## the brush settings it uses): a number or choice is an int, a toggle a bool. An
## action is a button that calls the method named by `property` on `target`.

enum Kind { NUMBER, CHOICE, TOGGLE, ACTION }

var label: String = ""
var kind: Kind = Kind.NUMBER
var target: Object = null
var property: StringName = &""
## For NUMBER.
var min_value: int = 0
var max_value: int = 100
var suffix: String = ""
## For CHOICE: one name per value, from 0, and optionally one icon id per value
## (assets/icons/ui/<id>.png).
var choices: PackedStringArray = PackedStringArray()
var icons: PackedStringArray = PackedStringArray()


static func number(option_label: String, owner: Object, name: StringName, low: int, high: int,
		unit: String = "") -> ToolOption:
	var option: ToolOption = ToolOption.new()
	option.label = option_label
	option.kind = Kind.NUMBER
	option.target = owner
	option.property = name
	option.min_value = low
	option.max_value = high
	option.suffix = unit
	return option


static func choice(option_label: String, owner: Object, name: StringName, names: PackedStringArray,
		icon_ids: PackedStringArray = PackedStringArray()) -> ToolOption:
	var option: ToolOption = ToolOption.new()
	option.label = option_label
	option.kind = Kind.CHOICE
	option.target = owner
	option.property = name
	option.choices = names
	option.icons = icon_ids
	return option


static func toggle(option_label: String, owner: Object, name: StringName) -> ToolOption:
	var option: ToolOption = ToolOption.new()
	option.label = option_label
	option.kind = Kind.TOGGLE
	option.target = owner
	option.property = name
	return option


static func action(option_label: String, owner: Object, method: StringName) -> ToolOption:
	var option: ToolOption = ToolOption.new()
	option.label = option_label
	option.kind = Kind.ACTION
	option.target = owner
	option.property = method
	return option


## Runs an ACTION option.
func run() -> void:
	target.call(property)


## The value of a NUMBER or CHOICE option.
func get_int() -> int:
	var value: int = target.get(property)
	return value


func set_int(value: int) -> void:
	target.set(property, value)


## The value of a TOGGLE option.
func get_bool() -> bool:
	var value: bool = target.get(property)
	return value


func set_bool(value: bool) -> void:
	target.set(property, value)
