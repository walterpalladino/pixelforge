class_name ShownWriter
extends RefCounted
## Writes changes to the picture as exported (RG8, see TargetCheck.picture_of())
## back to the layers that show them (M7-04, M7-08): each pixel to the shown layer
## whose opaque pixel shows it, pixels showing the background to `base` (the
## active layer, or the lowest shown one that can be painted). Locked and text
## layers are left (counted in `skipped`). Can write many times, as a stroke does;
## commands() then gives the undo steps for everything written.

## How many pixels could not be written.
var skipped: int = 0

var _shown: Array[Layer] = []
var _base: Layer
var _width: int
var _height: int
var _background: int
var _snapshots: Dictionary[Layer, Image] = {}
var _dirty: Dictionary[Layer, Rect2i] = {}


func _init(document: Document, base: Layer) -> void:
	for layer: Layer in document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			_shown.push_front(layer)
	_base = base
	_width = document.size.x
	_height = document.size.y
	_background = document.background_index


## Writes the pixels in `area` that differ between `before` and `after`.
func write(before: PackedByteArray, after: PackedByteArray, area: Rect2i) -> void:
	var inside: Rect2i = area.intersection(Rect2i(0, 0, _width, _height))
	var changed: Dictionary[Layer, Rect2i] = {}
	for y: int in range(inside.position.y, inside.end.y):
		for x: int in range(inside.position.x, inside.end.x):
			var index: int = TargetRule.index_at(after, _width, x, y, _background)
			if index == TargetRule.index_at(before, _width, x, y, _background):
				continue
			var owner: Layer = _base
			for layer: Layer in _shown:
				if layer.is_opaque(x, y):
					owner = layer
					break
			if owner == null or not owner.is_paintable():
				skipped += 1
				continue
			if not _snapshots.has(owner):
				_snapshots[owner] = owner.get_image().duplicate() as Image
			if owner.set_pixel(x, y, index):
				var pixel: Rect2i = Rect2i(x, y, 1, 1)
				changed[owner] = changed[owner].merge(pixel) if changed.has(owner) else pixel
	for layer: Layer in changed:
		_dirty[layer] = _dirty[layer].merge(changed[layer]) if _dirty.has(layer) else changed[layer]
		layer.mark_changed(changed[layer])


## The undo steps for what was written, one per layer changed.
func commands(what: String) -> Array[Command]:
	var parts: Array[Command] = []
	for layer: Layer in _dirty:
		var command: PixelCommand = PixelCommand.since(layer, _snapshots[layer], _dirty[layer], what)
		if command != null:
			parts.append(command)
	return parts


## Puts back every pixel written.
func revert() -> void:
	for layer: Layer in _dirty:
		var area: Rect2i = _dirty[layer]
		layer.get_image().blit_rect(_snapshots[layer], area, area.position)
		layer.mark_changed(area)
	_dirty.clear()
