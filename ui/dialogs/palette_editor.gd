class_name PaletteEditor
extends AcceptDialog
## Edits the active palette: one entry's colour (RGB, HSV or hex), moving and
## swapping entries with or without remapping pixels, gradients, sorting, merging
## duplicates, finding unused entries, size, reducing colours, bit depth and lock. Every change is
## an undo step; colour edits become one step when another entry is picked, an
## operation runs or the editor closes.
##
## Select an entry by clicking it; Shift-click selects a range (for gradients,
## sorting and swapping its two ends). Drag a swatch onto another to move it.

## The user wants to build a ramp starting at an entry.
signal ramp_requested(first: int)

const BIT_DEPTH_NAMES: PackedStringArray = ["2 bits", "3 bits", "4 bits", "6 bits", "8 bits"]

var grid: PaletteGrid:
	get:
		return _grid
var picker: ColorPicker:
	get:
		return _picker
## The last refusal or result, shown under the swatches.
var status: String:
	get:
		return _status.text

var _session: EditorSession = null
var _document: Document = null
var _grid: PaletteGrid = PaletteGrid.new()
var _picker: ColorPicker = ColorPicker.new()
var _entry_label: Label = Label.new()
var _status: Label = Label.new()
var _remap: CheckBox = CheckBox.new()
var _blend: OptionButton = OptionButton.new()
var _size: SpinBox = SpinBox.new()
var _reduce_by: SpinBox = SpinBox.new()
var _bit_depth: OptionButton = OptionButton.new()
var _snap_existing: CheckBox = CheckBox.new()
var _locked: CheckBox = CheckBox.new()
var _buttons: Dictionary[StringName, Button] = {}
## Set while the picker's own change is being applied, so it is not echoed back.
var _previewing: bool = false


func _init() -> void:
	title = "Palette"
	ok_button_text = "Close"
	exclusive = false
	var body: HBoxContainer = HBoxContainer.new()
	add_child(body)
	var left: VBoxContainer = VBoxContainer.new()
	body.add_child(left)
	left.add_child(_grid)
	_grid.entry_clicked.connect(_on_entry_clicked)
	_grid.entry_dragged.connect(_on_entry_dragged)
	_entry_label.name = "Entry"
	left.add_child(_entry_label)

	var order: HBoxContainer = _row(left)
	_remap.text = "Remap pixels"
	_remap.button_pressed = true
	_remap.tooltip_text = "On: pixels follow their colour, the picture looks the same.\n" \
		+ "Off: pixels keep their index, so the picture changes."
	order.add_child(_remap)
	_add_button(order, &"move_left", "", "Move the entry left", func() -> void: _move_selected(-1))
	_add_button(order, &"move_right", "", "Move the entry right", func() -> void: _move_selected(1))
	_add_button(order, &"swap", "Swap", "Swap the two ends of the range", _swap_range_ends)

	var spread: HBoxContainer = _row(left)
	_add_button(spread, &"gradient", "Gradient", "Blend the entries between the range ends", _spread_gradient)
	_blend.add_item("RGB", 0)
	_blend.add_item("OKLab", 1)
	_blend.select(1)
	spread.add_child(_blend)
	_add_button(spread, &"ramp", "Ramp…", "Build a colour ramp from the selected entry",
		func() -> void:
			_session.commit_palette_edit()
			ramp_requested.emit(_grid.selected_range().x))

	var tidy: HBoxContainer = _row(left)
	_add_button(tidy, &"sort_hue", "Sort: Hue", "Sort the range (or all) by hue",
		func() -> void: _sort(PaletteOps.SortKey.HUE))
	_add_button(tidy, &"sort_luminance", "Sort: Light", "Sort the range (or all) by lightness",
		func() -> void: _sort(PaletteOps.SortKey.LUMINANCE))
	_add_button(tidy, &"merge", "Merge Dupes", "Point pixels of repeated colours at the first one",
		func() -> void: _show(_session.merge_duplicate_colors(), "Duplicates merged."))
	_add_button(tidy, &"unused", "Find Unused", "Mark entries no pixel uses", find_unused)

	var setup: HBoxContainer = _row(left)
	setup.add_child(_label("Size"))
	_size.min_value = Palette.MIN_SIZE
	_size.max_value = Palette.MAX_SIZE
	_size.rounded = true
	setup.add_child(_size)
	_add_button(setup, &"resize", "Resize", "Change the number of entries",
		func() -> void: _show(_session.resize_palette(roundi(_size.value))))
	setup.add_child(_label("Depth"))
	for at: int in BIT_DEPTH_NAMES.size():
		_bit_depth.add_item(BIT_DEPTH_NAMES[at], Palette.BIT_DEPTHS[at])
	_bit_depth.item_selected.connect(_on_bit_depth_selected)
	setup.add_child(_bit_depth)
	_snap_existing.text = "Snap all"
	_snap_existing.tooltip_text = "Also snap the colours already in the palette"
	setup.add_child(_snap_existing)

	var reduce: HBoxContainer = _row(left)
	reduce.add_child(_label("Reduce by"))
	_reduce_by.name = "ReduceBy"
	_reduce_by.min_value = 1
	_reduce_by.max_value = Palette.MAX_SIZE - Palette.MIN_SIZE
	_reduce_by.rounded = true
	_reduce_by.value = 1
	reduce.add_child(_reduce_by)
	_add_button(reduce, &"reduce", "Reduce",
		"Remove this many entries: those whose loss changes the picture least.\n"
			+ "Their pixels take the closest kept colour; entries in cycle ranges stay.",
		func() -> void: reduce_colors(roundi(_reduce_by.value)))

	_locked.text = "Locked"
	_locked.tooltip_text = "A locked palette refuses every colour edit"
	_locked.toggled.connect(func(on: bool) -> void: _session.set_palette_locked(on))
	left.add_child(_locked)
	_status.name = "Status"
	left.add_child(_status)

	_picker.edit_alpha = false
	# Palette colours are plain sRGB: no HDR intensity.
	_picker.edit_intensity = false
	_picker.can_add_swatches = false
	_picker.presets_visible = false
	_picker.color_changed.connect(_on_picker_changed)
	# Godot's "Screen Recording permission missing!" link: the main screen warns
	# about it instead (ScreenPermissionDialog).
	ScreenPermission.hide_notice(_picker)
	body.add_child(_picker)
	visibility_changed.connect(func() -> void:
		if not visible and _session != null:
			_session.commit_palette_edit())


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	_on_document_changed()


## Selects an entry (making the live colour edit so far one undo step).
func select_entry(index: int, extend: bool = false) -> void:
	_session.commit_palette_edit()
	var palette: Palette = _document.get_palette()
	if extend:
		var end: int = clampi(index, 0, palette.size() - 1)
		_grid.range_end = end if end != _grid.selected else -1
	else:
		_grid.selected = clampi(index, 0, palette.size() - 1)
		_grid.range_end = -1
	_sync()


## Reduce Colours (L-04): removes `count` entries (EditorSession.reduce_palette()).
func reduce_colors(count: int) -> bool:
	var before: int = _document.get_palette().size()
	var problem: String = _session.reduce_palette(count)
	var after: int = _document.get_palette().size()
	return _show(problem, "Removed %d entries: %d left." % [before - after, after])


func find_unused() -> void:
	_grid.unused = _session.unused_palette_entries()
	_status.text = "%d unused entries." % _grid.unused.size()


func get_button(id: StringName) -> Button:
	return _buttons.get(id, null)


func set_remap(on: bool) -> void:
	_remap.button_pressed = on


func _on_document_changed() -> void:
	if _document != null:
		_document.palette_changed.disconnect(_on_palette_changed)
	_document = _session.document
	_document.palette_changed.connect(_on_palette_changed)
	_grid.selected = 0
	_grid.range_end = -1
	_grid.unused = PackedInt32Array()
	_on_palette_changed()


func _on_palette_changed() -> void:
	var palette: Palette = _document.get_palette()
	_grid.palette = palette
	_grid.selected = mini(_grid.selected, palette.size() - 1)
	if _grid.range_end >= palette.size():
		_grid.range_end = -1
	_sync()


## Shows the selected entry and the palette's settings.
func _sync() -> void:
	var palette: Palette = _document.get_palette()
	var color: Color = palette.get_color(_grid.selected)
	if not _previewing:
		_picker.color = color
	var span: Vector2i = _grid.selected_range()
	_entry_label.text = "Entry %d  #%s" % [_grid.selected, color.to_html(false)]
	if _grid.range_end >= 0:
		_entry_label.text += "   Range %d–%d" % [span.x, span.y]
	var source: int = _session.derived_source(_grid.selected)
	if source >= 0:
		_entry_label.text += "   Made from entry %d" % source
	_size.set_value_no_signal(palette.size())
	_reduce_by.max_value = maxi(1, palette.size() - Palette.MIN_SIZE)
	_bit_depth.select(Palette.BIT_DEPTHS.find(palette.bit_depth))
	_locked.set_pressed_no_signal(palette.locked)
	var locked: bool = palette.locked
	for id: StringName in _buttons:
		_buttons[id].disabled = locked and id != &"merge" and id != &"unused" and id != &"ramp"
	_bit_depth.disabled = locked
	_buttons[&"swap"].disabled = locked or _grid.range_end < 0
	_buttons[&"gradient"].disabled = locked or span.y - span.x < 2


func _on_entry_clicked(index: int, extend: bool) -> void:
	select_entry(index, extend)


func _on_entry_dragged(from: int, to: int) -> void:
	if _show(_session.move_palette_entry(from, to, _remap.button_pressed)):
		select_entry(to)


func _on_picker_changed(color: Color) -> void:
	_previewing = true
	_show(_session.preview_palette_color(_grid.selected, color))
	_previewing = false
	if _document.get_palette().locked or _session.derived_source(_grid.selected) >= 0:
		_picker.color = _document.get_palette().get_color(_grid.selected)


func _move_selected(steps: int) -> void:
	var to: int = _grid.selected + steps
	if to < 0 or to >= _document.get_palette().size():
		return
	if _show(_session.move_palette_entry(_grid.selected, to, _remap.button_pressed)):
		select_entry(to)


func _swap_range_ends() -> void:
	_show(_session.swap_palette_entries(_grid.selected, _grid.range_end, _remap.button_pressed))


func _spread_gradient() -> void:
	var span: Vector2i = _grid.selected_range()
	_show(_session.spread_palette_gradient(span.x, span.y, _blend.get_selected_id() == 1))


func _sort(key: PaletteOps.SortKey) -> void:
	var span: Vector2i = _grid.selected_range()
	if _grid.range_end < 0:
		span = Vector2i(0, _document.get_palette().size() - 1)
	_show(_session.sort_palette(span.x, span.y, key))


func _on_bit_depth_selected(at: int) -> void:
	_show(_session.set_palette_bit_depth(Palette.BIT_DEPTHS[at], _snap_existing.button_pressed))


## Shows a refusal, or `done` when there is none. Whether it went through.
func _show(problem: String, done: String = "") -> bool:
	_status.text = problem if not problem.is_empty() else done
	if not problem.is_empty():
		_sync()
	return problem.is_empty()


func _row(parent: Control) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	return row


func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	return label


func _add_button(row: HBoxContainer, id: StringName, text: String, tip: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.name = String(id)
	button.text = text
	if text.is_empty():
		button.icon = AppTheme.icon(id)
	button.tooltip_text = tip
	button.pressed.connect(action)
	row.add_child(button)
	_buttons[id] = button
