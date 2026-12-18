class_name StrictGuard
extends RefCounted
## Strict mode (M7-03): asked before each pixel a stroke writes, it refuses writes
## that would break a place of the document's target that is right now (a cell
## getting one colour too many). Places already broken can be painted, so they
## can be mended; the clash overlay shows them.
##
## Rules judge the picture as exported, so the guard works out what a write would
## change there: nothing under an opaque pixel of a shown layer above; with the
## active layer hidden or a Reference layer, nothing at all. The layers above and
## below are stacked once when the stroke begins (they do not change during it);
## the active layer is read as it is, so shape previews that put pixels back and
## paint again are judged right.

## A write was refused, with the rule's reason. Once per stroke, and again when
## the reason changes.
signal refused(message: String)

var _layer: Layer
var _size: Vector2i
var _background: int
var _shows_layer: bool
## RG8 bytes of the shown layers stacked above and below the active one.
var _above: PackedByteArray
var _below: PackedByteArray
var _shown: Callable
## One judge per rule of the mode, for this stroke.
var _judges: Array[RuleJudge] = []
var _told: String = ""


func _init(document: Document, layer: Layer, mode: TargetMode) -> void:
	_layer = layer
	_shown = _shown_at
	_size = document.size
	_background = document.background_index
	_shows_layer = layer.visible and layer.kind != Layer.Kind.REFERENCE
	var above: Array[Image] = []
	var below: Array[Image] = []
	var passed: bool = false
	for other: Layer in document.get_layers():
		if other == layer:
			passed = true
		elif other.visible and other.kind != Layer.Kind.REFERENCE:
			if passed:
				above.append(other.get_image())
			else:
				below.append(other.get_image())
	_above = _stacked(above)
	_below = _stacked(below)
	for rule: TargetRule in mode.rules:
		_judges.append(rule.judge(_shown, _size, _background, document.get_palette().get_colors()))


## Whether the stroke may write `index` (with `coverage`) at `pixel` of the layer.
func allows(pixel: Vector2i, index: int, coverage: int) -> bool:
	if not _shows_layer or not Rect2i(Vector2i.ZERO, _size).has_point(pixel):
		return true
	var at: int = (pixel.y * _size.x + pixel.x) * 2
	if _above[at + 1] != 0:
		return true
	var after: int = index
	if coverage == IndexImage.TRANSPARENT:
		after = _below[at] if _below[at + 1] != 0 else _background
	var old: int = _shown_at(pixel.x, pixel.y)
	if after == old:
		return true
	for judge: RuleJudge in _judges:
		var why: String = judge.refusal(pixel, after)
		if not why.is_empty():
			if why != _told:
				_told = why
				refused.emit(why)
			return false
	for judge: RuleJudge in _judges:
		judge.wrote(pixel, old, after)
	return true


## The stroke put pixels back (a shape's preview): the judges count again.
func forget() -> void:
	for judge: RuleJudge in _judges:
		judge.forget()


## The index the exported picture shows at `x`, `y` now.
func _shown_at(x: int, y: int) -> int:
	var at: int = (y * _size.x + x) * 2
	if _above[at + 1] != 0:
		return _above[at]
	if _layer.is_opaque(x, y):
		return _layer.get_index(x, y)
	return _below[at] if _below[at + 1] != 0 else _background


func _stacked(pictures: Array[Image]) -> PackedByteArray:
	if pictures.is_empty():
		var clear: PackedByteArray = PackedByteArray()
		clear.resize(_size.x * _size.y * 2)
		return clear
	return Composite.flatten(pictures).get_data()
