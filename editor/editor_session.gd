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
	if _tools.is_busy():
		return false
	var command: Command = _undo_stack.undo()
	if command is LayersCommand:
		set_active_layer((command as LayersCommand).active_before)
	return command != null


## Whether a step was redone. Not during a stroke.
func redo() -> bool:
	if _tools.is_busy():
		return false
	var command: Command = _undo_stack.redo()
	if command is LayersCommand:
		set_active_layer((command as LayersCommand).active_after)
	return command != null


# Layer operations: each is one undo step and returns what stopped it, or "".

const PROBLEM_BUSY: String = "Finish the stroke first."
const PROBLEM_FULL: String = "A document holds at most 32 layers."
const PROBLEM_LAST: String = "A document needs at least one layer."
const PROBLEM_NO_LAYER: String = "There is no layer selected."


## Adds an empty pixel layer above the active one and makes it active.
func add_layer() -> String:
	var problem: String = _can_add()
	if not problem.is_empty():
		return problem
	return _insert_above_active(_document.new_layer(next_layer_name()), "New Layer")


## Adds a copy of the active layer above it and makes the copy active.
func duplicate_layer() -> String:
	var problem: String = _can_add()
	if problem.is_empty() and _active_layer == null:
		problem = PROBLEM_NO_LAYER
	if not problem.is_empty():
		return problem
	var copy: Layer = _active_layer.clone()
	copy.name = "%s copy" % _active_layer.name
	return _insert_above_active(copy, "Duplicate Layer")


## Adds a Reference layer showing a truecolour picture, above the active layer.
func add_reference_layer(picture: Image, layer_name: String) -> String:
	var problem: String = _can_add()
	if not problem.is_empty():
		return problem
	if picture == null or picture.is_empty():
		return "The picture could not be read."
	var shown: Image = picture.duplicate() as Image
	shown.convert(Image.FORMAT_RGBA8)
	var layer: Layer = _document.new_layer(layer_name, Layer.Kind.REFERENCE)
	layer.reference_image = shown
	return _insert_above_active(layer, "Add Reference Layer")


## Deletes the active layer; the one below it becomes active.
func delete_layer() -> String:
	if _tools.is_busy():
		return PROBLEM_BUSY
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	if _document.layer_count() <= 1:
		return PROBLEM_LAST
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	layers.remove_at(at)
	_push_layers(layers, "Delete Layer", layers[maxi(0, at - 1)])
	return ""


## Moves the layer at `from` to `to` (0 is the bottom).
func move_layer(from: int, to: int) -> String:
	if _tools.is_busy():
		return PROBLEM_BUSY
	var count: int = _document.layer_count()
	if from < 0 or from >= count or to < 0 or to >= count or from == to:
		return "The layer cannot move there."
	var layers: Array[Layer] = _document.get_layers()
	var layer: Layer = layers[from]
	layers.remove_at(from)
	layers.insert(to, layer)
	_push_layers(layers, "Move Layer", _active_layer)
	return ""


## Puts the active layer's opaque pixels onto the layer below and removes it.
## Both must be visible, unlocked pixel layers.
func merge_down() -> String:
	if _tools.is_busy():
		return PROBLEM_BUSY
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	if at == 0:
		return "There is no layer below to merge into."
	var upper: Layer = layers[at]
	var lower: Layer = layers[at - 1]
	var problem: String = _merge_problem([lower, upper])
	if not problem.is_empty():
		return problem
	var merged: Image = Composite.over(lower.get_image(), upper.get_image())
	layers.remove_at(at)
	var command: LayersCommand = LayersCommand.new(_document, layers, "Merge Down", lower, _active_layer)
	command.change_picture(lower, merged)
	_undo_stack.push(command)
	set_active_layer(lower)
	return ""


## Merges every visible pixel layer into the lowest of them. Hidden layers and
## Reference layers stay as they are.
func flatten_visible() -> String:
	if _tools.is_busy():
		return PROBLEM_BUSY
	var merged_layers: Array[Layer] = []
	for layer: Layer in _document.get_layers():
		if layer.visible and layer.kind == Layer.Kind.PIXEL:
			merged_layers.append(layer)
	if merged_layers.size() < 2:
		return "Flattening needs two or more visible pixel layers."
	var problem: String = _merge_problem(merged_layers)
	if not problem.is_empty():
		return problem
	var pictures: Array[Image] = []
	for layer: Layer in merged_layers:
		pictures.append(layer.get_image())
	var bottom: Layer = merged_layers[0]
	var layers: Array[Layer] = []
	for layer: Layer in _document.get_layers():
		if layer == bottom or not merged_layers.has(layer):
			layers.append(layer)
	var command: LayersCommand = LayersCommand.new(_document, layers, "Flatten Visible", bottom, _active_layer)
	command.change_picture(bottom, Composite.flatten(pictures))
	_undo_stack.push(command)
	set_active_layer(bottom)
	return ""


func rename_layer(layer: Layer, new_name: String) -> String:
	var wanted: String = new_name.strip_edges()
	if wanted.is_empty():
		return "A layer needs a name."
	if _document.index_of(layer) < 0:
		return PROBLEM_NO_LAYER
	if wanted != layer.name:
		_undo_stack.push(RenameLayerCommand.new(layer, wanted))
	return ""


## Shows only `layer`; if it already is the only visible layer, shows them all.
## Visibility is not an undo step.
func solo_layer(layer: Layer) -> void:
	var alone: bool = layer.visible
	for other: Layer in _document.get_layers():
		if other != layer and other.visible:
			alone = false
	for other: Layer in _document.get_layers():
		other.visible = alone or other == layer


## "Layer N" with the lowest N from the layer count up that no layer uses.
func next_layer_name() -> String:
	var used: Dictionary[String, bool] = {}
	for layer: Layer in _document.get_layers():
		used[layer.name] = true
	var number: int = _document.layer_count() + 1
	while used.has("Layer %d" % number):
		number += 1
	return "Layer %d" % number


func _can_add() -> String:
	if _tools.is_busy():
		return PROBLEM_BUSY
	if _document.is_full():
		return PROBLEM_FULL
	return ""


func _insert_above_active(layer: Layer, what: String) -> String:
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	layers.insert(at + 1 if at >= 0 else layers.size(), layer)
	_push_layers(layers, what, layer)
	return ""


func _push_layers(layers: Array[Layer], what: String, active_then: Layer) -> void:
	_undo_stack.push(LayersCommand.new(_document, layers, what, active_then, _active_layer))
	set_active_layer(active_then)


## Why these layers cannot be merged, or "".
static func _merge_problem(layers: Array[Layer]) -> String:
	for layer: Layer in layers:
		if layer.kind != Layer.Kind.PIXEL:
			return "Only pixel layers can be merged; \"%s\" is not one." % layer.name
		if not layer.visible:
			return "Show \"%s\" before merging it." % layer.name
		if layer.locked:
			return "Unlock \"%s\" before merging it." % layer.name
	return ""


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
