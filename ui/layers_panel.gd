class_name LayersPanel
extends VBoxContainer
## The layers of the document, top layer first, in the right dock.
##
## - Click a row to make its layer active; double-click the name to rename it.
## - Drag a row up or down to reorder.
## - V, L, A, C: visibility, lock, alpha lock, cycling. Alt-click V shows only that
##   layer (again: shows all).
## - Buttons below: new, duplicate, delete, move up and down, merge down, flatten
##   visible, add a reference image. New layers are refused past 32.

## An operation was refused; the text says why.
signal problem(text: String)
## The user wants to pick a picture for a new Reference layer.
signal reference_requested

## How far the pointer moves before a press on a row becomes a drag.
const DRAG_THRESHOLD: float = 6.0

var _session: EditorSession = null
var _document: Document = null
var _count: Label = Label.new()
var _scroll: ScrollContainer = ScrollContainer.new()
var _list: VBoxContainer = VBoxContainer.new()
var _rows: Array[LayerRow] = []
var _buttons: Dictionary[StringName, Button] = {}
## Rows whose thumbnail needs drawing again.
var _stale: Dictionary[Layer, bool] = {}
var _refresh_pending: bool = false
## The row pressed, and where, while a drag may start or is under way.
var _press_row: LayerRow = null
var _press_at: Vector2 = Vector2.ZERO
var _dragging: bool = false


func _init() -> void:
	name = "LayersPanel"
	var title: HBoxContainer = HBoxContainer.new()
	var heading: Label = Label.new()
	heading.text = "Layers"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(heading)
	_count.name = "Count"
	title.add_child(_count)
	add_child(title)
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list.name = "Rows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 1)
	_scroll.add_child(_list)
	var bar: HFlowContainer = HFlowContainer.new()
	bar.name = "Buttons"
	add_child(bar)
	_add_button(bar, &"new", "New", "New layer", func() -> void: _report(_session.add_layer()))
	_add_button(bar, &"duplicate", "Dup", "Duplicate layer", func() -> void: _report(_session.duplicate_layer()))
	_add_button(bar, &"delete", "Del", "Delete layer", func() -> void: _report(_session.delete_layer()))
	_add_button(bar, &"up", "Up", "Move layer up", func() -> void: _move_active(1))
	_add_button(bar, &"down", "Down", "Move layer down", func() -> void: _move_active(-1))
	_add_button(bar, &"merge", "Merge", "Merge down", func() -> void: _report(_session.merge_down()))
	_add_button(bar, &"flatten", "Flatten", "Flatten visible layers",
		func() -> void: _report(_session.flatten_visible()))
	_add_button(bar, &"reference", "Ref…", "Add a reference image", func() -> void: reference_requested.emit())


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	session.active_layer_changed.connect(func(_layer: Layer) -> void: _sync_state())
	_on_document_changed()


## The rows, top layer first.
func get_rows() -> Array[LayerRow]:
	return _rows.duplicate()


func get_button(id: StringName) -> Button:
	return _buttons.get(id, null)


## Draws the thumbnails that changed. Runs once per frame by itself; tests call it.
func refresh_thumbnails() -> void:
	_refresh_pending = false
	for row: LayerRow in _rows:
		if _stale.has(row.layer):
			row.set_thumbnail(Thumbnail.of_layer(_document, row.layer, LayerRow.THUMBNAIL_BOX))
	_stale.clear()


## Handles a mouse event on a row: press selects, a drag moves the layer,
## double-click renames. Public so tests can drive it.
func handle_row_input(row: LayerRow, event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed and click.double_click:
			row.begin_rename()
		elif click.pressed:
			_session.set_active_layer(row.layer)
			_press_row = row
			_press_at = click.global_position
			_dragging = false
		elif _press_row != null:
			if _dragging:
				_drop(click.global_position)
			_end_drag()
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _press_row != null:
		if not _dragging and motion.global_position.distance_to(_press_at) >= DRAG_THRESHOLD:
			_dragging = true
		if _dragging:
			_show_drop(motion.global_position)


## The row a drop at a global position lands on: the nearest row by height.
func row_at(global_point: Vector2) -> LayerRow:
	var best: LayerRow = null
	for row: LayerRow in _rows:
		var rect: Rect2 = row.get_global_rect()
		if global_point.y < rect.end.y or best == null:
			best = row
			if global_point.y < rect.end.y:
				break
	return best


func _add_button(bar: HFlowContainer, id: StringName, text: String, tip: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.name = String(id)
	# The pixel icon when there is one; the short label otherwise.
	button.icon = AppTheme.icon(StringName("layer_" + String(id)))
	if button.icon == null:
		button.text = text
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	bar.add_child(button)
	_buttons[id] = button


func _on_document_changed() -> void:
	if _document != null:
		_document.layers_changed.disconnect(_rebuild)
		_document.layer_properties_changed.disconnect(_on_layer_properties_changed)
		_document.layer_pixels_changed.disconnect(_on_layer_pixels_changed)
		_document.palette_changed.disconnect(_on_palette_changed)
		_document.properties_changed.disconnect(_on_palette_changed)
	_document = _session.document
	_document.layers_changed.connect(_rebuild)
	_document.layer_properties_changed.connect(_on_layer_properties_changed)
	_document.layer_pixels_changed.connect(_on_layer_pixels_changed)
	_document.palette_changed.connect(_on_palette_changed)
	# The pixel aspect changes the thumbnails' shape.
	_document.properties_changed.connect(_on_palette_changed)
	_rebuild()


func _rebuild() -> void:
	_end_drag()
	var kept: Dictionary[Layer, LayerRow] = {}
	for row: LayerRow in _rows:
		kept[row.layer] = row
	_rows.clear()
	for row: Node in _list.get_children():
		_list.remove_child(row)
	var layers: Array[Layer] = _document.get_layers()
	layers.reverse()
	for layer: Layer in layers:
		var row: LayerRow = kept.get(layer, null)
		if row == null:
			row = LayerRow.new(layer)
			row.row_input.connect(handle_row_input)
			row.visibility_clicked.connect(_on_visibility_clicked)
			row.rename_submitted.connect(_on_rename_submitted)
			_stale[layer] = true
		kept.erase(layer)
		_list.add_child(row)
		_rows.append(row)
	for gone: Layer in kept:
		kept[gone].queue_free()
	_queue_thumbnails()
	_sync_state()


## Highlights the active row and enables the buttons that can act now.
func _sync_state() -> void:
	var active: Layer = _session.get_active_layer()
	for row: LayerRow in _rows:
		row.set_active(row.layer == active)
	var count: int = _document.layer_count()
	_count.text = "%d / %d" % [count, Document.MAX_LAYERS]
	var at: int = _document.index_of(active)
	var full: bool = _document.is_full()
	for id: StringName in [&"new", &"duplicate", &"reference"]:
		_buttons[id].disabled = full
	_buttons[&"new"].tooltip_text = EditorSession.PROBLEM_FULL if full else "New layer"
	_buttons[&"duplicate"].tooltip_text = EditorSession.PROBLEM_FULL if full else "Duplicate layer"
	_buttons[&"reference"].tooltip_text = EditorSession.PROBLEM_FULL if full else "Add a reference image"
	_buttons[&"delete"].disabled = count <= 1
	_buttons[&"up"].disabled = at < 0 or at >= count - 1
	_buttons[&"down"].disabled = at <= 0
	_buttons[&"merge"].disabled = at <= 0


func _on_layer_properties_changed(layer: Layer) -> void:
	for row: LayerRow in _rows:
		if row.layer == layer:
			row.refresh()
			if layer.kind == Layer.Kind.REFERENCE:
				_stale[layer] = true
				_queue_thumbnails()


func _on_layer_pixels_changed(layer: Layer, _rect: Rect2i) -> void:
	_stale[layer] = true
	_queue_thumbnails()


func _on_palette_changed() -> void:
	for row: LayerRow in _rows:
		_stale[row.layer] = true
	_queue_thumbnails()


func _queue_thumbnails() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		refresh_thumbnails.call_deferred()


func _on_visibility_clicked(row: LayerRow, alt: bool) -> void:
	if alt:
		_session.solo_layer(row.layer)
	else:
		row.layer.visible = not row.layer.visible
	row.refresh()


func _on_rename_submitted(row: LayerRow, new_name: String) -> void:
	_report(_session.rename_layer(row.layer, new_name))
	row.refresh()


func _move_active(steps: int) -> void:
	var at: int = _document.index_of(_session.get_active_layer())
	_report(_session.move_layer(at, at + steps))


func _show_drop(global_point: Vector2) -> void:
	var target: LayerRow = row_at(global_point)
	var from: int = _rows.find(_press_row)
	var to: int = _rows.find(target)
	for row: LayerRow in _rows:
		var side: int = 0
		if row == target and to != from:
			side = -1 if to < from else 1
		row.set_drop_line(side)


func _drop(global_point: Vector2) -> void:
	var target: LayerRow = row_at(global_point)
	if target == null or target == _press_row:
		return
	_report(_session.move_layer(_document.index_of(_press_row.layer), _document.index_of(target.layer)))


func _end_drag() -> void:
	for row: LayerRow in _rows:
		row.set_drop_line(0)
	_press_row = null
	_dragging = false


func _report(text: String) -> void:
	if not text.is_empty():
		problem.emit(text)
