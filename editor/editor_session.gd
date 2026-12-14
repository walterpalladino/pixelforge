class_name EditorSession
extends RefCounted
## Everything the editor works on: the document, its undo stack, the active layer
## and the tools. The UI sends input here; nothing here knows about the UI.

signal document_changed
signal active_layer_changed(layer: Layer)
signal tile_mode_changed(on: bool)
signal symmetry_changed

var document: Document:
	get:
		return _document
var undo_stack: UndoStack:
	get:
		return _undo_stack
var tools: ToolManager:
	get:
		return _tools
## Strokes wrap around the canvas edges, for seamless tiles.
var tile_mode: bool = false:
	set(value):
		if value != tile_mode:
			tile_mode = value
			tile_mode_changed.emit(value)

## The brush Pencil and Line paint with, whose size Box and Ellipse use as line width.
var brush: BrushSettings:
	get:
		return _brush
## Mirrors what Pencil, Line, Eraser, Box, Ellipse and Fill paint. The axis starts
## in the middle of each document; change it with set_symmetry_*().
var symmetry: Symmetry:
	get:
		return _symmetry

var _document: Document = null
var _undo_stack: UndoStack = null
var _tools: ToolManager = ToolManager.new()
var _active_layer: Layer = null
var _brush: BrushSettings = BrushSettings.new()
var _symmetry: Symmetry = Symmetry.new()


func _init(edited: Document) -> void:
	_tools.add(PencilTool.new(_brush))
	_tools.add(LineTool.new(_brush))
	_tools.add(BoxTool.new(_brush))
	_tools.add(EllipseTool.new(_brush))
	_tools.add(FillTool.new())
	_tools.add(EraserTool.new())
	_tools.add(EyedropperTool.new())
	set_document(edited)


## Starts working on another document, with a fresh undo history.
func set_document(edited: Document) -> void:
	_tools.cancel()
	if _document != null:
		_document.layers_changed.disconnect(_on_layers_changed)
		_document.size_changed.disconnect(_on_size_changed)
	_document = edited
	_undo_stack = UndoStack.new(edited)
	_document.layers_changed.connect(_on_layers_changed)
	_document.size_changed.connect(_on_size_changed)
	_active_layer = null
	_on_layers_changed()
	_symmetry.axis = Vector2(edited.size) / 2.0
	document_changed.emit()
	symmetry_changed.emit()


func set_symmetry_mode(mode: Symmetry.Mode) -> void:
	if mode != _symmetry.mode:
		_symmetry.mode = mode
		symmetry_changed.emit()


## Moves the axis, kept on the canvas and on whole or half pixels.
func set_symmetry_axis(axis: Vector2) -> void:
	var kept: Vector2 = axis.clamp(Vector2.ZERO, Vector2(_document.size))
	var before: Vector2 = _symmetry.axis
	_symmetry.axis = kept
	if _symmetry.axis != before:
		symmetry_changed.emit()


func centre_symmetry_axis() -> void:
	set_symmetry_axis(Vector2(_document.size) / 2.0)


## Starts a new document with one empty layer. `preset` may be null for a custom size.
func new_document(size: Vector2i, preset: CanvasPreset = null) -> void:
	var made: Document = Document.create(size)
	if preset != null:
		made.preset_id = preset.id
		made.pixel_aspect = preset.pixel_aspect
	made.mark_saved("")
	set_document(made)


## Opens a .pforge file. Returns what went wrong, or an empty string; on failure
## the current document stays.
func open(path: String) -> String:
	var result: LoadResult = DocumentFile.read(path)
	if not result.is_ok():
		return result.error
	set_document(result.document)
	return ""


## Saves to a .pforge file and makes the document clean. Returns what went wrong,
## or an empty string.
func save(path: String) -> String:
	_tools.cancel()
	var problem: String = DocumentFile.write(_document, path, Thumbnail.of(_document))
	if problem.is_empty():
		_document.mark_saved(path)
		_undo_stack.mark_saved()
	return problem


# Canvas operations: whole document, every layer (locks do not apply), one undo step each.

## Resizes the canvas; `anchor` per axis is -1, 0 or 1 (see CanvasOps.resized).
func resize_canvas(new_size: Vector2i, anchor: Vector2i) -> bool:
	if not Document.is_valid_size(new_size) or new_size == _document.size or _tools.is_busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.resized(layer.get_image(), new_size, anchor))
	return _push_canvas(pictures, new_size, _document.pixel_aspect, "Resize Canvas")


func flip_canvas(horizontal: bool) -> bool:
	if _tools.is_busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.flipped(layer.get_image(), horizontal))
	return _push_canvas(pictures, _document.size, _document.pixel_aspect,
		"Flip Horizontal" if horizontal else "Flip Vertical")


## Rotating swaps the axes, so the pixel aspect turns over too.
func rotate_canvas(clockwise: bool) -> bool:
	if _tools.is_busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.rotated(layer.get_image(), clockwise))
	var turned: Vector2i = Vector2i(_document.size.y, _document.size.x)
	return _push_canvas(pictures, turned, 1.0 / _document.pixel_aspect,
		"Rotate 90° Clockwise" if clockwise else "Rotate 90° Counter-clockwise")


func _push_canvas(pictures: Array[Image], new_size: Vector2i, pixel_aspect: float, what: String) -> bool:
	# The preset no longer describes a canvas of another size.
	var preset: CanvasPreset = CanvasPreset.find(_document.preset_id)
	var preset_id: StringName = _document.preset_id if preset != null and preset.size == new_size else &""
	var after: CanvasCommand.State = CanvasCommand.state_after(_document, pictures, pixel_aspect, preset_id)
	after.size = new_size
	after.raw_size = new_size.x * new_size.y * 2
	_undo_stack.push(CanvasCommand.new(_document, after, what))
	return true


## The layer tools paint on, or null if the document has none.
func get_active_layer() -> Layer:
	return _active_layer


func set_active_layer(layer: Layer) -> bool:
	if _document.index_of(layer) < 0:
		return false
	if layer != _active_layer:
		_active_layer = layer
		active_layer_changed.emit(layer)
	return true


func press(pixel: Vector2i, button: Tool.Ink) -> void:
	_tools.press(self, pixel, button)


func drag(pixel: Vector2i) -> void:
	_tools.drag(pixel)


func release(pixel: Vector2i, button: Tool.Ink) -> void:
	_tools.release(pixel, button)


## Whether a step was undone. Not during a stroke.
func undo() -> bool:
	return not _tools.is_busy() and _undo_stack.undo() != null


## Whether a step was redone. Not during a stroke.
func redo() -> bool:
	return not _tools.is_busy() and _undo_stack.redo() != null


## A resized or rotated canvas puts the axis back in the middle.
func _on_size_changed(_size: Vector2i) -> void:
	centre_symmetry_axis()


## Keeps the active layer in the document: the top layer when it was removed.
func _on_layers_changed() -> void:
	if _document.index_of(_active_layer) >= 0:
		return
	var top: Layer = null
	if _document.layer_count() > 0:
		top = _document.get_layer(_document.layer_count() - 1)
	if top != _active_layer:
		_active_layer = top
		active_layer_changed.emit(top)
