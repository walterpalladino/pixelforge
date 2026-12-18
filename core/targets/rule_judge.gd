class_name RuleJudge
extends RefCounted
## Judges the writes of one stroke against one rule, for strict mode (M7-03). A
## fill asks once per pixel, so a rule may hand out a judge that remembers what
## it has counted (see CellColorsRule); this one asks the rule every time.
##
## `shown` is a Callable(x: int, y: int) -> int giving the index each pixel of the
## exported picture shows now. The guard tells the judge of every change it
## allows (wrote()), and to forget what it counted when pixels change behind its
## back (a shape preview put back).

var _rule: TargetRule
var _shown: Callable
var _size: Vector2i
var _background: int
## The palette's colours, for rules that use them.
var _colors: PackedColorArray


func _init(rule: TargetRule, shown: Callable, picture_size: Vector2i, background: int,
		colors: PackedColorArray = PackedColorArray()) -> void:
	_rule = rule
	_shown = shown
	_size = picture_size
	_background = background
	_colors = colors


## Why making `pixel` show `index` is refused, or an empty string (see
## TargetRule.refusal()).
func refusal(pixel: Vector2i, index: int) -> String:
	return _rule.refusal(_shown, _size, _background, pixel, index, _colors)


## `pixel` now shows `index` instead of `old`.
func wrote(_pixel: Vector2i, _old: int, _index: int) -> void:
	pass


## Pixels changed without wrote(): count again.
func forget() -> void:
	pass
