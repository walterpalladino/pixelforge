class_name PaletteSetCommand
extends Command
## A change to the document's set of palettes or to its palette blend: adding,
## removing or renaming a palette, and every edit of the blend timeline. It keeps
## the palette list, the active palette, every palette's name and the blend from
## before and after, so removed palettes stay alive for undo.

var _document: Document
var _label: String
var _palettes_before: Array[Palette]
var _palettes_after: Array[Palette]
var _active_before: int
var _active_after: int
var _blend_before: PaletteBlend
var _blend_after: PaletteBlend
var _names_before: Dictionary[Palette, String] = {}
var _names_after: Dictionary[Palette, String] = {}


## Starts from the document as it is; change what the command will do with the
## setters below, then push it.
func _init(document: Document, what: String) -> void:
	_document = document
	_label = what
	_palettes_before = document.get_palettes()
	_palettes_after = _palettes_before.duplicate()
	_active_before = document.active_palette
	_active_after = _active_before
	_blend_before = document.palette_blend.clone()
	_blend_after = _blend_before.clone()
	for palette: Palette in _palettes_before:
		_names_before[palette] = palette.name
		_names_after[palette] = palette.name


## The palette list and active palette after the change.
func set_palettes(palettes: Array[Palette], active: int) -> void:
	_palettes_after = palettes.duplicate()
	_active_after = active
	for palette: Palette in palettes:
		if not _names_after.has(palette):
			_names_after[palette] = palette.name
			_names_before[palette] = palette.name


func set_palette_name(palette: Palette, palette_name: String) -> void:
	_names_after[palette] = palette_name


## The blend to change; edits to it become the blend after the change.
func blend() -> PaletteBlend:
	return _blend_after


func changes_anything() -> bool:
	return _palettes_before != _palettes_after or _active_before != _active_after \
		or not _blend_before.equals(_blend_after) or _names_before != _names_after


func apply() -> void:
	_restore(_palettes_after, _active_after, _names_after, _blend_after)


func revert() -> void:
	_restore(_palettes_before, _active_before, _names_before, _blend_before)


func weight() -> int:
	return 256 + (_palettes_before.size() + _palettes_after.size()) * 64


func label() -> String:
	return _label


func _restore(palettes: Array[Palette], active: int, names: Dictionary[Palette, String], shown: PaletteBlend) -> void:
	# Names change even on locked palettes: a name is not a colour.
	for palette: Palette in names:
		palette.name = names[palette]
	_document.set_palettes(palettes, active)
	# After the list: set_palettes() drops stops of palettes that left it.
	_document.palette_blend.assign(shown)
