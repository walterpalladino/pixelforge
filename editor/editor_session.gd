class_name EditorSession
extends RefCounted
## Everything the editor works on: the document, its undo stack, the active layer
## and the tools. The UI sends input here; nothing here knows about the UI.

signal document_changed
signal active_layer_changed(layer: Layer)

var document: Document:
	get:
		return _document
var undo_stack: UndoStack:
	get:
		return _undo_stack
var tools: ToolManager:
	get:
		return _tools

var _document: Document = null
var _undo_stack: UndoStack = null
var _tools: ToolManager = ToolManager.new()
var _active_layer: Layer = null


func _init(edited: Document) -> void:
	_tools.add(PencilTool.new())
	set_document(edited)


## Starts working on another document, with a fresh undo history.
func set_document(edited: Document) -> void:
	_tools.cancel()
	if _document != null:
		_document.layers_changed.disconnect(_on_layers_changed)
	_document = edited
	_undo_stack = UndoStack.new(edited)
	_document.layers_changed.connect(_on_layers_changed)
	_active_layer = null
	_on_layers_changed()
	document_changed.emit()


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
