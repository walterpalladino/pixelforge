class_name ToolManager
extends RefCounted
## The tools, which one is active, and the routing of strokes to it. Only one
## stroke runs at a time: pressing the other button during a stroke is ignored.

signal tool_changed(tool: Tool)

var active_tool: Tool:
	get:
		return _active

var _tools: Array[Tool] = []
var _active: Tool = null
var _stroke_button: Tool.Ink = Tool.Ink.PRIMARY
var _pressed: bool = false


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
		tool_changed.emit(tool)
	return true


## Selects the tool whose single key this is. Whether one was found and selected.
func select_by_key(keycode: Key) -> bool:
	for tool: Tool in _tools:
		if tool.key == keycode:
			return select(tool.id)
	return false


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	if _pressed or _active == null:
		return
	_pressed = true
	_stroke_button = button
	_active.press(session, pixel, button)


func drag(pixel: Vector2i) -> void:
	if _pressed:
		_active.drag(pixel)


## Ends the stroke if `button` is the one that started it.
func release(pixel: Vector2i, button: Tool.Ink) -> void:
	if _pressed and button == _stroke_button:
		_pressed = false
		_active.release(pixel)


## Abandons the stroke under way, if any.
func cancel() -> void:
	if _pressed:
		_pressed = false
		_active.cancel()


## Whether a stroke is under way.
func is_busy() -> bool:
	return _pressed or (_active != null and _active.is_busy())
