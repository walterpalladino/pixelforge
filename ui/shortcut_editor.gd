class_name ShortcutEditor
extends VBoxContainer
## The Shortcuts page of Edit > Preferences (M6-06): every action under its group,
## with its keys. Set Key… or a double click waits for a key and makes it the
## action's only one; Add Key… adds it. A key another action has is not taken from
## it unasked: the note names that action, and Use Here moves the key. Changes go
## straight into the Actions; the dialog puts them back on Cancel.

## Waiting for a key started or ended.
signal capturing_changed(on: bool)

const LIST_HEIGHT: float = 116.0

var _actions: Actions = null
var _list: Tree = Tree.new()
var _rows: Dictionary[StringName, TreeItem] = {}
var _note: Label = Label.new()
var _use_here: Button = Button.new()
var _set_key: Button = Button.new()
var _add_key: Button = Button.new()
var _clear: Button = Button.new()
var _default: Button = Button.new()
var _all_defaults: Button = Button.new()
var _capturing: bool = false
## Whether the key waited for replaces the action's keys.
var _replace: bool = true
## The key another action has, waiting for Use Here; KEY_NONE for none.
var _pending_key: int = KEY_NONE
var _pending_replace: bool = true


func _init() -> void:
	name = "Shortcuts"
	add_theme_constant_override("separation", 6)
	_list.name = "ShortcutList"
	_list.columns = 2
	_list.hide_root = true
	_list.select_mode = Tree.SELECT_ROW
	_list.custom_minimum_size = Vector2(0.0, LIST_HEIGHT)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.set_column_expand_ratio(0, 3)
	_list.set_column_expand_ratio(1, 2)
	_list.set_column_clip_content(1, true)
	_list.item_selected.connect(_on_selected)
	_list.item_activated.connect(func() -> void: start_capture(true))
	add_child(_list)

	var note_row: HBoxContainer = HBoxContainer.new()
	_note.name = "ShortcutNote"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.custom_minimum_size = Vector2(200.0, 0.0)
	note_row.add_child(_note)
	_use_here.name = "UseHere"
	_use_here.text = "Use Here"
	_use_here.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_use_here.pressed.connect(use_here)
	note_row.add_child(_use_here)
	add_child(note_row)

	var buttons: HBoxContainer = HBoxContainer.new()
	var texts: Dictionary[Button, String] = {
		_set_key: "Set Key…", _add_key: "Add Key…", _clear: "Clear", _default: "Default", _all_defaults: "All Defaults",
	}
	for button: Button in texts:
		button.text = texts[button]
		button.name = texts[button].trim_suffix("…").replace(" ", "")
		buttons.add_child(button)
	_set_key.tooltip_text = "Press a key for the selected action; it replaces the action's keys."
	_add_key.tooltip_text = "Press a key to add to the selected action's keys."
	_default.tooltip_text = "Give the selected action its original keys."
	_all_defaults.tooltip_text = "Give every action its original keys."
	_set_key.pressed.connect(start_capture.bind(true))
	_add_key.pressed.connect(start_capture.bind(false))
	_clear.pressed.connect(func() -> void:
		_end_capture("")
		_actions.clear_keys(get_selected()))
	_default.pressed.connect(func() -> void:
		_end_capture("")
		_actions.reset(get_selected()))
	_all_defaults.pressed.connect(func() -> void:
		_end_capture("")
		_actions.reset_all())
	add_child(buttons)
	_end_capture("")


## Lists the actions, by group.
func set_actions(actions: Actions) -> void:
	_actions = actions
	_list.clear()
	_rows.clear()
	var root: TreeItem = _list.create_item()
	for group: String in actions.groups():
		var heading: TreeItem = _list.create_item(root)
		heading.set_text(0, group)
		for column: int in 2:
			heading.set_selectable(column, false)
		for action: Actions.Action in actions.in_group(group):
			var row: TreeItem = _list.create_item(heading)
			row.set_text(0, action.label.trim_suffix("…"))
			row.set_metadata(0, action.id)
			_rows[action.id] = row
	actions.changed.connect(_show_keys)
	_show_keys()


## Shows the keys again, and forgets an unanswered conflict.
func refresh() -> void:
	_end_capture("")
	_show_keys()


func select_action(id: StringName) -> void:
	var row: TreeItem = _rows.get(id, null)
	if row != null:
		row.select(0)
		_list.scroll_to_item(row)
		_on_selected()


## The selected action's id, or an empty StringName.
func get_selected() -> StringName:
	var row: TreeItem = _list.get_selected()
	return row.get_metadata(0) if row != null and row.get_metadata(0) != null else &""


## The keys shown for an action.
func keys_shown(id: StringName) -> String:
	return _rows[id].get_text(1)


func get_note() -> String:
	return _note.text


func is_capturing() -> bool:
	return _capturing


## Waits for a key for the selected action: the next key pressed replaces its keys
## (`replace`) or is added to them. Esc stops waiting.
func start_capture(replace: bool) -> void:
	var id: StringName = get_selected()
	if id.is_empty():
		return
	_replace = replace
	_pending_key = KEY_NONE
	_use_here.visible = false
	_set_capturing(true)
	_note.text = "Press a key for %s. Esc stops." % _actions.get_action(id).full_name()


## A key press while waiting: gives it to the selected action, or says why not.
## Whether the event was taken.
func capture(event: InputEventKey) -> bool:
	if not _capturing:
		return false
	if not event.pressed or event.echo or Actions.MODIFIERS.has(event.keycode):
		return true
	var key: int = Actions.key_of(event)
	if key == KEY_ESCAPE:
		_end_capture("")
		return true
	var action: Actions.Action = _actions.get_action(get_selected())
	var refused: String = Actions.refusal(key)
	var holder: Actions.Action = _actions.owner_of(key)
	if not refused.is_empty():
		_end_capture(refused)
	elif holder == action:
		_end_capture("%s already has %s." % [action.full_name(), Actions.key_text(key)])
	elif holder != null:
		_end_capture("%s is used by %s." % [Actions.key_text(key), holder.full_name()])
		_pending_key = key
		_pending_replace = _replace
		_use_here.visible = true
		_use_here.tooltip_text = "Take %s from %s and give it to %s." % [Actions.key_text(key), holder.full_name(),
			action.full_name()]
	else:
		_end_capture("")
		_actions.assign(action.id, key, _replace)
	return true


## Moves the key of the last conflict to the selected action.
func use_here() -> void:
	var key: int = _pending_key
	_end_capture("")
	if key != KEY_NONE and not get_selected().is_empty():
		_actions.assign(get_selected(), key, _pending_replace)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and _capturing and is_visible_in_tree() and capture(key):
		get_viewport().set_input_as_handled()


func _on_selected() -> void:
	_end_capture("")
	_sync_buttons()


func _end_capture(note: String) -> void:
	_set_capturing(false)
	_pending_key = KEY_NONE
	_use_here.visible = false
	_note.text = note
	_sync_buttons()


func _set_capturing(on: bool) -> void:
	if on != _capturing:
		_capturing = on
		capturing_changed.emit(on)
	_set_key.text = "Waiting…" if on and _replace else "Set Key…"
	_add_key.text = "Waiting…" if on and not _replace else "Add Key…"


func _sync_buttons() -> void:
	var action: Actions.Action = _actions.get_action(get_selected()) if _actions != null else null
	_set_key.disabled = action == null
	_add_key.disabled = action == null or action.keys.is_empty() or action.keys.size() >= Actions.MAX_KEYS
	_clear.disabled = action == null or action.keys.is_empty()
	_default.disabled = action == null or action.is_default()


func _show_keys() -> void:
	for id: StringName in _rows:
		var action: Actions.Action = _actions.get_action(id)
		var text: String = action.keys_text()
		_rows[id].set_text(1, text)
		_rows[id].set_tooltip_text(1, text)
		_rows[id].set_tooltip_text(0, action.full_name())
	_sync_buttons()
