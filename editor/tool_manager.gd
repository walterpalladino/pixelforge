class_name ToolManager
extends RefCounted
## The tools, which one is active, and the routing of strokes to it. Only one
## stroke runs at a time: pressing the other button during a stroke is ignored.
##
## Holding Alt when a stroke starts picks with the eyedropper instead of the active
## tool, unless the tool takes Alt itself (Select by colour subtracts with it). Alt pressed during a stroke goes to the tool (Box and Ellipse grow from
## the centre).

signal tool_changed(tool: Tool)
## A stroke started, moved, ended or was abandoned.
signal stroke_changed

var active_tool: Tool:
	get:
		return _active

## The tool that picks while Alt is held.
var picker_id: StringName = &"eyedropper"

var _tools: Array[Tool] = []
var _active: Tool = null
## The tool running the stroke under way: the active one or the picker.
var _stroke_tool: Tool = null
var _stroke_button: Tool.Ink = Tool.Ink.PRIMARY
var _pressed: bool = false
var _shift: bool = false
var _alt: bool = false


## Adds a tool. The first one added becomes active.
func add(tool: Tool) -> void:
	_tools.append(tool)
	if _active == null:
		_active = tool


func get_tools() -> Array[Tool]:
	return _tools.duplicate()


## The tool with this id, or null.
func get_tool(tool_id: StringName) -> Tool:
	for tool: Tool in _tools:
		if tool.id == tool_id:
			return tool
	return null


## Whether the tool became active. Refused during a stroke.
func select(tool_id: StringName) -> bool:
	var tool: Tool = get_tool(tool_id)
	if tool == null or is_busy():
		return false
	if tool != _active:
		_active = tool
		tool.set_modifiers(_shift, _alt)
		tool_changed.emit(tool)
	return true


## Selects the tool whose single key this is. Whether one was found and selected.
func select_by_key(keycode: Key) -> bool:
	for tool: Tool in _tools:
		if tool.key == keycode:
			return select(tool.id)
	return false


## The Shift and Alt keys held now.
func set_modifiers(shift_down: bool, alt_down: bool) -> void:
	_shift = shift_down
	_alt = alt_down
	var tool: Tool = _stroke_tool if _pressed else _active
	if tool != null:
		tool.set_modifiers(shift_down, alt_down)


## The tool a stroke starting now would use.
func tool_for_press() -> Tool:
	var picker: Tool = get_tool(picker_id)
	if _alt and picker != null and not _active.takes_alt():
		return picker
	return _active


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	if _pressed or _active == null:
		return
	_pressed = true
	_stroke_button = button
	_stroke_tool = tool_for_press()
	_stroke_tool.set_modifiers(_shift, _alt)
	_stroke_tool.press(session, pixel, button)
	stroke_changed.emit()


func drag(pixel: Vector2i) -> void:
	if _pressed:
		_stroke_tool.drag(pixel)
		stroke_changed.emit()


## Ends the stroke if `button` is the one that started it.
func release(pixel: Vector2i, button: Tool.Ink) -> void:
	if _pressed and button == _stroke_button:
		_pressed = false
		_stroke_tool.release(pixel)
		_stroke_tool = null
		stroke_changed.emit()


## Abandons the stroke under way, if any.
func cancel() -> void:
	if _pressed:
		_pressed = false
		_stroke_tool.cancel()
		_stroke_tool = null
		stroke_changed.emit()


## The guide of the stroke under way (see Tool.guide_points), or nothing.
func guide_points() -> PackedVector2Array:
	return _stroke_tool.guide_points() if _pressed else PackedVector2Array()


func guide_is_radial() -> bool:
	return _pressed and _stroke_tool.guide_is_radial()


## Whether a stroke is under way.
func is_busy() -> bool:
	return _pressed or (_active != null and _active.is_busy())
