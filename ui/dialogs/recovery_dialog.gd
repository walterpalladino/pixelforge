class_name RecoveryDialog
extends ConfirmationDialog
## Shown on start when PixelForge closed without saving last time (M6-10): the
## autosaved documents, newest first. Restore opens the chosen one as unsaved
## work; Delete throws it away; Later keeps them all for the next start.

## The chosen autosave should be opened.
signal restore_requested(entry: Autosave.Entry)

const LIST_SIZE: Vector2 = Vector2(380.0, 96.0)

var _list: ItemList = ItemList.new()
var _entries: Array[Autosave.Entry] = []


func _init() -> void:
	title = "Recover Unsaved Work"
	ok_button_text = "Restore"
	cancel_button_text = "Later"
	add_button("Delete", false, "delete")
	var column: VBoxContainer = VBoxContainer.new()
	var note: Label = Label.new()
	note.text = "PixelForge closed without saving. These documents were autosaved:"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(LIST_SIZE.x, 0.0)
	column.add_child(note)
	_list.name = "Autosaves"
	_list.custom_minimum_size = LIST_SIZE
	_list.item_activated.connect(func(_at: int) -> void:
		hide()
		_restore())
	column.add_child(_list)
	add_child(column)
	confirmed.connect(_restore)
	custom_action.connect(func(_action: StringName) -> void: delete_selected())


func prepare(entries: Array[Autosave.Entry]) -> void:
	_entries = entries.duplicate()
	_list.clear()
	for entry: Autosave.Entry in _entries:
		var at: int = _list.add_item(entry.describe())
		_list.set_item_tooltip(at, entry.file_path if not entry.file_path.is_empty() else "Never saved")
	if not _entries.is_empty():
		_list.select(0)


func get_entries() -> Array[Autosave.Entry]:
	return _entries.duplicate()


func select(at: int) -> void:
	_list.select(at)


## Throws away the chosen autosave; closes when none is left.
func delete_selected() -> void:
	var at: int = _selected()
	if at < 0:
		return
	Autosave.discard_files(_entries[at].id)
	_entries.remove_at(at)
	prepare(_entries)
	if _entries.is_empty():
		hide()


func _restore() -> void:
	var at: int = _selected()
	if at >= 0:
		restore_requested.emit(_entries[at])


func _selected() -> int:
	var chosen: PackedInt32Array = _list.get_selected_items()
	return chosen[0] if not chosen.is_empty() else -1
