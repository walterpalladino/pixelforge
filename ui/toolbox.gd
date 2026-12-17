class_name Toolbox
extends GridContainer
## The tool buttons, in two columns. One button per tool, pressed for the active
## tool; the tooltip names the tool and its key (show_keys()). Each button shows the tool's
## pixel icon (assets/icons/ui/<id>.png), or its label when there is none.

var _tools: ToolManager = null
var _buttons: Dictionary[StringName, Button] = {}
var _group: ButtonGroup = ButtonGroup.new()


func _init() -> void:
	name = "Toolbox"
	columns = 2


## Shows a button for each of the manager's tools.
func set_tools(tools: ToolManager) -> void:
	if _tools != null:
		_tools.tool_changed.disconnect(_on_tool_changed)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_buttons.clear()
	_tools = tools
	for tool: Tool in tools.get_tools():
		var button: Button = Button.new()
		button.name = String(tool.id)
		button.icon = AppTheme.icon(tool.id)
		if button.icon != null:
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			button.text = tool.label
		button.tooltip_text = "%s (%s)" % [tool.label, OS.get_keycode_string(tool.key)]
		button.toggle_mode = true
		button.button_group = _group
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_button_pressed.bind(tool.id))
		add_child(button)
		_buttons[tool.id] = button
	tools.tool_changed.connect(_on_tool_changed)
	_on_tool_changed(tools.active_tool)


## Puts each tool's key in its tooltip ("Pencil (B)"), by tool id; an empty text
## for a tool with no key.
func show_keys(texts: Dictionary[StringName, String]) -> void:
	for tool: Tool in _tools.get_tools():
		var key: String = texts.get(tool.id, "")
		_buttons[tool.id].tooltip_text = tool.label if key.is_empty() else "%s (%s)" % [tool.label, key]


func get_button(tool_id: StringName) -> Button:
	return _buttons.get(tool_id, null)


func _on_button_pressed(tool_id: StringName) -> void:
	if not _tools.select(tool_id):
		# Refused during a stroke: keep showing the active tool.
		_on_tool_changed(_tools.active_tool)


func _on_tool_changed(tool: Tool) -> void:
	# Without signals the group does not release the other buttons: set each one.
	for tool_id: StringName in _buttons:
		_buttons[tool_id].set_pressed_no_signal(tool != null and tool.id == tool_id)
