class_name ToolOptionsPanel
extends VBoxContainer
## The active tool's settings, below the toolbox: one control per ToolOption, and
## the symmetry settings for tools that mirror.

## A setting changed (the canvas updates its brush outline).
signal option_changed

const SYMMETRY_NAMES: PackedStringArray = ["Off", "Horizontal", "Vertical", "Both"]
const SYMMETRY_ICONS: Array[StringName] = [&"symmetry_none", &"symmetry_horizontal", &"symmetry_vertical",
	&"symmetry_both"]

var _session: EditorSession = null
## The options shown, in row order.
var _options: Array[ToolOption] = []
var _title: Label = Label.new()
var _rows: VBoxContainer = VBoxContainer.new()
var _symmetry_box: VBoxContainer = VBoxContainer.new()
var _symmetry_mode: OptionButton = OptionButton.new()
var _centre_axis: Button = Button.new()


func _init() -> void:
	name = "ToolOptions"
	_title.name = "Title"
	_title.theme_type_variation = &"HeaderSmall"
	add_child(_title)
	_rows.name = "Rows"
	add_child(_rows)
	_symmetry_box.name = "Symmetry"
	add_child(_symmetry_box)
	_symmetry_box.add_child(HSeparator.new())
	_symmetry_box.add_child(_labelled("Symmetry", _symmetry_mode))
	for at: int in SYMMETRY_NAMES.size():
		_symmetry_mode.add_icon_item(AppTheme.icon(SYMMETRY_ICONS[at]), SYMMETRY_NAMES[at], at)
	_symmetry_mode.item_selected.connect(_on_symmetry_selected)
	AppTheme.tint_item_icons(_symmetry_mode)
	_centre_axis.text = "Centre axis"
	_centre_axis.icon = AppTheme.icon(&"centre_axis")
	_centre_axis.pressed.connect(func() -> void: _session.centre_symmetry_axis())
	_symmetry_box.add_child(_centre_axis)


func set_session(session: EditorSession) -> void:
	if _session != null:
		_session.tools.tool_changed.disconnect(_on_tool_changed)
		_session.symmetry_changed.disconnect(_sync_symmetry)
		_session.brush.changed.disconnect(sync_values)
	_session = session
	session.tools.tool_changed.connect(_on_tool_changed)
	session.symmetry_changed.connect(_sync_symmetry)
	session.brush.changed.connect(sync_values)
	_on_tool_changed(session.tools.active_tool)
	_sync_symmetry()


## The controls for the shown options, in order (for tests).
func get_option_controls() -> Array[Control]:
	var controls: Array[Control] = []
	for row: Node in _rows.get_children():
		controls.append(row.get_child(row.get_child_count() - 1) as Control)
	return controls


## Builds the rows again, for options whose choices changed (the font list).
func rebuild() -> void:
	if _session != null:
		_on_tool_changed(_session.tools.active_tool)


## Shows the options' current values, for changes made elsewhere (shortcuts,
## shared brush settings).
func sync_values() -> void:
	var controls: Array[Control] = get_option_controls()
	for at: int in mini(_options.size(), controls.size()):
		var option: ToolOption = _options[at]
		var spin: SpinBox = controls[at] as SpinBox
		var choices: OptionButton = controls[at] as OptionButton
		var check: CheckBox = controls[at] as CheckBox
		if spin != null:
			spin.set_value_no_signal(option.get_int())
		elif choices != null:
			choices.select(option.get_int())
		elif check != null:
			check.set_pressed_no_signal(option.get_bool())


func _on_tool_changed(tool: Tool) -> void:
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_title.text = tool.label if tool != null else ""
	_symmetry_box.visible = tool != null and tool.uses_symmetry()
	_options.clear()
	if tool == null:
		return
	_options = tool.get_options()
	for option: ToolOption in _options:
		_rows.add_child(_row_for(option))


func _row_for(option: ToolOption) -> Control:
	match option.kind:
		ToolOption.Kind.ACTION:
			var button: Button = Button.new()
			button.text = option.label
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(option.run)
			var row: HBoxContainer = HBoxContainer.new()
			row.add_child(button)
			return row
		ToolOption.Kind.TOGGLE:
			var check: CheckBox = CheckBox.new()
			check.text = option.label
			check.button_pressed = option.get_bool()
			check.toggled.connect(_on_toggled.bind(option))
			var row: HBoxContainer = HBoxContainer.new()
			row.add_child(check)
			return row
		ToolOption.Kind.CHOICE:
			var choices: OptionButton = OptionButton.new()
			# Long names (system fonts) are cut rather than widening the dock.
			choices.fit_to_longest_item = false
			choices.clip_text = true
			for at: int in option.choices.size():
				choices.add_item(option.choices[at], at)
				if at < option.icons.size():
					choices.set_item_icon(at, AppTheme.icon(StringName(option.icons[at])))
			AppTheme.tint_item_icons(choices)
			choices.select(option.get_int())
			choices.item_selected.connect(_on_number.bind(option))
			return _labelled(option.label, choices)
		_:
			var spin: SpinBox = SpinBox.new()
			spin.min_value = option.min_value
			spin.max_value = option.max_value
			spin.step = 1.0
			spin.rounded = true
			spin.suffix = option.suffix
			spin.value = option.get_int()
			spin.value_changed.connect(_on_spin.bind(option))
			return _labelled(option.label, spin)


func _labelled(text: String, control: Control) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.focus_mode = Control.FOCUS_CLICK
	row.add_child(control)
	return row


func _on_number(value: int, option: ToolOption) -> void:
	option.set_int(value)
	option_changed.emit()


func _on_spin(value: float, option: ToolOption) -> void:
	_on_number(roundi(value), option)


func _on_toggled(on: bool, option: ToolOption) -> void:
	option.set_bool(on)
	option_changed.emit()


func _on_symmetry_selected(at: int) -> void:
	_session.set_symmetry_mode(at as Symmetry.Mode)


func _sync_symmetry() -> void:
	_symmetry_mode.select(_session.symmetry.mode)
