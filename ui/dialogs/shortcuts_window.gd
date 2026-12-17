class_name ShortcutsWindow
extends AcceptDialog
## Help > Keyboard Shortcuts (M6-16): every command that has a key, with the keys
## it has now, under its group. Change Shortcuts... opens the Shortcuts page of
## Preferences, where they are changed.

## The user wants to change the keys.
signal change_requested

const LIST_SIZE: Vector2 = Vector2(400.0, 250.0)

var _actions: Actions = null
var _list: Tree = Tree.new()


func _init() -> void:
	title = "Keyboard Shortcuts"
	ok_button_text = "Close"
	add_button("Change Shortcuts…", true, "change")
	custom_action.connect(func(_action: StringName) -> void:
		hide()
		change_requested.emit())
	_list.name = "ShortcutList"
	_list.columns = 2
	_list.hide_root = true
	_list.select_mode = Tree.SELECT_ROW
	_list.custom_minimum_size = LIST_SIZE
	_list.set_column_expand_ratio(0, 3)
	_list.set_column_expand_ratio(1, 2)
	add_child(_list)
	about_to_popup.connect(refresh)


func set_actions(actions: Actions) -> void:
	_actions = actions
	refresh()


## Lists the keys as they are now.
func refresh() -> void:
	_list.clear()
	if _actions == null:
		return
	var root: TreeItem = _list.create_item()
	for group: String in _actions.groups():
		var heading: TreeItem = null
		for action: Actions.Action in _actions.in_group(group):
			if action.keys.is_empty():
				continue
			if heading == null:
				heading = _list.create_item(root)
				heading.set_text(0, group)
				for column: int in 2:
					heading.set_selectable(column, false)
			var row: TreeItem = _list.create_item(heading)
			row.set_text(0, action.label.trim_suffix("…"))
			row.set_text(1, action.keys_text())
			row.set_tooltip_text(1, action.keys_text())


## Each listed command as "Group > Name: keys", in order.
func listed() -> PackedStringArray:
	var lines: PackedStringArray = []
	var root: TreeItem = _list.get_root()
	if root == null:
		return lines
	for heading: TreeItem in root.get_children():
		for row: TreeItem in heading.get_children():
			lines.append("%s > %s: %s" % [heading.get_text(0), row.get_text(0), row.get_text(1)])
	return lines
