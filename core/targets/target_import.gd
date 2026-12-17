class_name TargetImport
extends RefCounted
## A picture read from a machine's own file format (TargetExporter.read(), M7-09):
## the mode and screen it is for, its pixels (RG8 indices in the mode's palette)
## and what the target keeps per cell, or an error.

var error: String = ""
var warnings: Array[String] = []
var mode_id: StringName = &""
var screen_id: StringName = &""
var pixels: Image = null
## Null when the mode keeps nothing per cell.
var cells: TargetCells = null
## The document's background colour (an index), or -1 to leave the usual one.
var background: int = -1


static func failure(message: String) -> TargetImport:
	var made: TargetImport = TargetImport.new()
	made.error = message
	return made


static func of(mode: StringName, screen: StringName, picture: Image, kept: TargetCells) -> TargetImport:
	var made: TargetImport = TargetImport.new()
	made.mode_id = mode
	made.screen_id = screen
	made.pixels = picture
	made.cells = kept
	return made


func is_ok() -> bool:
	return error.is_empty()


## The document it makes with `profile`: the mode's size and palette, the target
## set, the pixels in one layer named `title`, and the cells; null when the
## profile has no such mode or screen.
func make_document(profile: TargetProfile, title: String) -> Document:
	var document: Document = profile.make_document(mode_id, screen_id)
	if document == null:
		return null
	var layer: Layer = document.get_layer(0)
	if not title.is_empty():
		layer.name = title
	layer.set_image(pixels)
	if background >= 0:
		document.background_index = background
	document.set_target_cells(cells)
	document.mark_saved("")
	return document
