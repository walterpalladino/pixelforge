class_name PaletteCommand
extends Command
## A change to the active palette's colours (and maybe its size, bit depth, name
## and lock, when another palette replaces it),
## and, when the edit moves colours between entries, the pixels that follow them:
## every layer's indices and the primary, secondary and background indices.
##
## Applies even to a locked palette, so undo works after locking it.

var _document: Document
var _palette: Palette
var _before: PackedColorArray
var _after: PackedColorArray
var _bits_before: int
var _bits_after: int
var _name_before: String
var _name_after: String
var _locked_before: bool
var _locked_after: bool
## Whether the name and lock change too. Otherwise they stay as they are when the
## command runs (locking is a setting, not an undo step).
var _replaces: bool = false
var _label: String
var _pictures: Array[LayersCommand.PictureChange] = []
## Primary, secondary and background index.
var _indices_before: Vector3i
var _indices_after: Vector3i


## `before` is the colours the change starts from (the palette's own when empty:
## for edits already shown live, pass the colours from before them).
func _init(document: Document, after: PackedColorArray, what: String,
		before: PackedColorArray = PackedColorArray()) -> void:
	_document = document
	_palette = document.get_palette()
	_before = before if not before.is_empty() else _palette.get_colors()
	_after = after
	_bits_before = _palette.bit_depth
	_bits_after = _palette.bit_depth
	_name_before = _palette.name
	_name_after = _palette.name
	_locked_before = _palette.locked
	_locked_after = _palette.locked
	_label = what
	_indices_before = Vector3i(document.primary_index, document.secondary_index, document.background_index)
	_indices_after = _indices_before


## Also passes every layer's pixels, and the document's indices, through `table`.
## Layers whose pixels do not change are left out.
func remap(table: PackedByteArray) -> void:
	_indices_after = Vector3i(table[_indices_before.x], table[_indices_before.y], table[_indices_before.z])
	if PaletteOps.is_identity(table):
		return
	for layer: Layer in _document.get_layers():
		if layer.kind == Layer.Kind.REFERENCE:
			continue
		var picture: Image = PaletteOps.remapped(layer.get_image(), table)
		if not IndexImage.same(picture, layer.get_image()):
			_pictures.append(LayersCommand.PictureChange.new(layer, layer.get_image(), picture))


func set_bit_depth(bits: int) -> void:
	_bits_after = bits


## Takes the name and lock of another palette too (one replacing this one).
func set_identity(palette_name: String, is_locked: bool) -> void:
	_name_after = palette_name
	_locked_after = is_locked
	_replaces = true


## Whether applying changes anything.
func changes_anything() -> bool:
	return _before != _after or _bits_before != _bits_after \
		or _name_before != _name_after or _locked_before != _locked_after or not _pictures.is_empty() \
		or _indices_before != _indices_after


func apply() -> void:
	_set_palette(_after, _bits_after, _name_after, _locked_after)
	for change: LayersCommand.PictureChange in _pictures:
		change.layer.set_image(change.picture(change.after))
	_set_indices(_indices_after)


func revert() -> void:
	_set_palette(_before, _bits_before, _name_before, _locked_before)
	for change: LayersCommand.PictureChange in _pictures:
		change.layer.set_image(change.picture(change.before))
	_set_indices(_indices_before)


func weight() -> int:
	var total: int = 64 + (_before.size() + _after.size()) * 16
	for change: LayersCommand.PictureChange in _pictures:
		total += change.before.size() + change.after.size()
	return total


func label() -> String:
	return _label


func _set_palette(colors: PackedColorArray, bits: int, palette_name: String, is_locked: bool) -> void:
	if not _replaces:
		palette_name = _palette.name
		is_locked = _palette.locked
	_palette.locked = false
	# Colours go in at full depth: they were snapped when first made.
	_palette.bit_depth = Palette.DEFAULT_BIT_DEPTH
	_palette.set_colors(colors)
	_palette.bit_depth = bits
	_palette.name = palette_name
	_palette.locked = is_locked


func _set_indices(indices: Vector3i) -> void:
	_document.primary_index = indices.x
	_document.secondary_index = indices.y
	_document.background_index = indices.z
