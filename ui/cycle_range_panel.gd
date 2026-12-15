class_name CycleRangePanel
extends VBoxContainer
## The cycle-range editor in the right dock (M3-11). It edits the set the active
## layer animates with: the layer's own ranges, or the document's set (the one
## Deluxe Paint and ILBM use) when "Use document ranges" is on.
##
## Each range has two lines: on/off, number, first and last index, overlap flag,
## move and delete; then speed (steps per second), direction and mode. A range an
## earlier one overlaps shows "!": the earlier range wins on the shared indices.
## Every edit is one undo step, through the session.

## An edit was refused; the text says why.
signal problem(text: String)

## Short, to fit the dock; the tooltip spells them out.
const DIRECTION_NAMES: PackedStringArray = ["Fwd", "Rev", "Ping"]
const MODE_NAMES: PackedStringArray = ["Step", "Smooth"]
const DIRECTION_ICONS: PackedStringArray = ["dir_forward", "dir_reverse", "dir_ping_pong"]
const MODE_ICONS: PackedStringArray = ["mode_step", "mode_smooth"]
const INDEX_WIDTH: float = 52.0
const SPEED_WIDTH: float = 64.0

var _session: EditorSession = null
var _document: Document = null
var _count: Label = Label.new()
var _source: Label = Label.new()
var _use_document: CheckBox = CheckBox.new()
var _rows: VBoxContainer = VBoxContainer.new()
var _add: Button = Button.new()


func _init() -> void:
	name = "CycleRangePanel"
	var title: HBoxContainer = HBoxContainer.new()
	var heading: Label = Label.new()
	heading.text = "Cycle ranges"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(heading)
	_count.name = "Count"
	title.add_child(_count)
	add_child(title)
	_source.name = "Source"
	_source.clip_text = true
	add_child(_source)
	_use_document.name = "UseDocument"
	_use_document.text = "Use document ranges"
	_use_document.tooltip_text = "On: the layer animates with the document's set (Deluxe Paint, ILBM).\n" \
		+ "Off: it has its own ranges."
	_use_document.toggled.connect(func(on: bool) -> void: _report(_session.set_layer_uses_document_ranges(on)))
	add_child(_use_document)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_add.name = "Add"
	_add.text = "Add range"
	_add.icon = AppTheme.icon(&"range_add")
	_add.tooltip_text = "Add a range from the primary to the secondary index"
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(func() -> void: _report(_session.add_range()))
	add_child(_add)


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	session.active_layer_changed.connect(func(_layer: Layer) -> void: refresh())
	_on_document_changed()


func row_count() -> int:
	return _rows.get_child_count()


## The block of range `at`, for tests: its controls are named Active, Number,
## Start, End, Overlap, Up, Down, Delete, Speed, Direction and Mode.
func get_row(at: int) -> Control:
	return _rows.get_child(at) as Control


func get_control(at: int, control_name: String) -> Control:
	return get_row(at).find_child(control_name, true, false) as Control


## Shows the edited set as it is now.
func refresh() -> void:
	var ranges: CycleRangeSet = _session.edited_ranges()
	var layer: Layer = _session.get_active_layer()
	var reference: bool = layer != null and layer.kind == Layer.Kind.REFERENCE
	_count.text = "%d / %d" % [ranges.count(), CycleRangeSet.MAX_RANGES]
	if layer == null:
		_source.text = "Document set"
	elif _session.edits_document_ranges():
		_source.text = "Document set, used by %s" % layer.name
	else:
		_source.text = "Own set of %s" % layer.name
	_source.tooltip_text = _source.text
	_use_document.disabled = layer == null or reference
	_use_document.set_pressed_no_signal(layer != null and layer.use_document_ranges)
	_add.disabled = ranges.is_full() or reference
	# Rows are kept while their number stays, so a field being typed in keeps focus.
	while _rows.get_child_count() > ranges.count():
		var gone: Node = _rows.get_child(_rows.get_child_count() - 1)
		_rows.remove_child(gone)
		gone.queue_free()
	while _rows.get_child_count() < ranges.count():
		_rows.add_child(_make_row(_rows.get_child_count()))
	var shadowed: PackedInt32Array = CycleMath.shadowed(ranges)
	for at: int in ranges.count():
		_fill_row(at, ranges.get_range(at), shadowed.has(at), ranges.count())


func _on_document_changed() -> void:
	if _document != null:
		_document.ranges_changed.disconnect(refresh)
		_document.layer_ranges_changed.disconnect(_on_layer_changed)
		_document.layer_properties_changed.disconnect(_on_layer_changed)
	_document = _session.document
	_document.ranges_changed.connect(refresh)
	_document.layer_ranges_changed.connect(_on_layer_changed)
	_document.layer_properties_changed.connect(_on_layer_changed)
	refresh()


func _on_layer_changed(_layer: Layer) -> void:
	refresh()


func _make_row(at: int) -> Control:
	var block: VBoxContainer = VBoxContainer.new()
	block.name = "Range%d" % at
	block.add_theme_constant_override("separation", 1)
	var first: HBoxContainer = HBoxContainer.new()
	block.add_child(first)
	var active: CheckBox = CheckBox.new()
	active.name = "Active"
	active.tooltip_text = "Animate this range"
	active.focus_mode = Control.FOCUS_NONE
	active.toggled.connect(func(_on: bool) -> void: _edit(at))
	first.add_child(active)
	var number: Label = Label.new()
	number.name = "Number"
	number.custom_minimum_size = Vector2(14.0, 0.0)
	first.add_child(number)
	for field: String in ["Start", "End"]:
		var index: SpinBox = SpinBox.new()
		index.name = field
		index.min_value = 0
		index.max_value = CycleRange.MAX_INDEX
		index.custom_minimum_size = Vector2(INDEX_WIDTH, 0.0)
		index.tooltip_text = "First index" if field == "Start" else "Last index"
		index.value_changed.connect(func(_value: float) -> void: _edit(at))
		first.add_child(index)
	var overlap: Button = Button.new()
	overlap.name = "Overlap"
	overlap.icon = AppTheme.icon(&"warning")
	overlap.flat = true
	overlap.focus_mode = Control.FOCUS_NONE
	overlap.tooltip_text = "An earlier range covers some of these indices: it wins there."
	first.add_child(overlap)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first.add_child(spacer)
	_icon_button(first, "Delete", &"layer_delete", "Delete the range",
		func() -> void: _report(_session.remove_range(at)))

	var second: HBoxContainer = HBoxContainer.new()
	block.add_child(second)
	var speed: SpinBox = SpinBox.new()
	speed.name = "Speed"
	speed.min_value = CycleRange.MIN_SPEED
	speed.max_value = CycleRange.MAX_SPEED
	speed.step = 0.1
	speed.custom_minimum_size = Vector2(SPEED_WIDTH, 0.0)
	speed.tooltip_text = "Steps per second: one step moves every colour one slot"
	speed.value_changed.connect(func(_value: float) -> void: _edit(at))
	second.add_child(speed)
	second.add_child(_options("Direction", DIRECTION_NAMES, DIRECTION_ICONS, "Which way the colours move: forward (up the range), reverse, or ping-pong (up and back)", at))
	second.add_child(_options("Mode", MODE_NAMES, MODE_ICONS, "Step: one slot per step. Smooth: blends between steps.", at))
	_icon_button(second, "Up", &"layer_up", "Move the range earlier (earlier ranges win overlaps)",
		func() -> void: _report(_session.move_range(at, at - 1)))
	_icon_button(second, "Down", &"layer_down", "Move the range later",
		func() -> void: _report(_session.move_range(at, at + 1)))
	block.add_child(HSeparator.new())
	return block


func _fill_row(at: int, cycle: CycleRange, is_shadowed: bool, count: int) -> void:
	(get_control(at, "Active") as CheckBox).set_pressed_no_signal(cycle.active)
	(get_control(at, "Number") as Label).text = str(at + 1)
	var palette_top: int = _document.get_palette().size() - 1
	var start: SpinBox = get_control(at, "Start") as SpinBox
	start.max_value = maxi(palette_top, cycle.start_index)
	start.set_value_no_signal(cycle.start_index)
	var end: SpinBox = get_control(at, "End") as SpinBox
	end.max_value = maxi(palette_top, cycle.end_index)
	end.set_value_no_signal(cycle.end_index)
	get_control(at, "Overlap").visible = is_shadowed
	(get_control(at, "Speed") as SpinBox).set_value_no_signal(cycle.speed)
	(get_control(at, "Direction") as OptionButton).select(cycle.direction)
	(get_control(at, "Mode") as OptionButton).select(cycle.mode)
	(get_control(at, "Up") as Button).disabled = at == 0
	(get_control(at, "Down") as Button).disabled = at == count - 1


## Sends the row's fields to the session as the new range `at`.
func _edit(at: int) -> void:
	var start: int = roundi((get_control(at, "Start") as SpinBox).value)
	var end: int = roundi((get_control(at, "End") as SpinBox).value)
	var edited: CycleRange = CycleRange.create(mini(start, end), maxi(start, end),
		(get_control(at, "Speed") as SpinBox).value,
		(get_control(at, "Direction") as OptionButton).selected as CycleRange.Direction,
		(get_control(at, "Mode") as OptionButton).selected as CycleRange.Mode)
	edited.active = (get_control(at, "Active") as CheckBox).button_pressed
	_report(_session.set_range(at, edited))
	# Swapped ends, clamped values: show what was stored.
	refresh()


func _options(option_name: String, names: PackedStringArray, icons: PackedStringArray, tip: String,
		at: int) -> OptionButton:
	var options: OptionButton = OptionButton.new()
	options.name = option_name
	options.tooltip_text = tip
	options.focus_mode = Control.FOCUS_NONE
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.clip_text = true
	# Narrow enough for the dock; the full name shows when the list opens.
	options.fit_to_longest_item = false
	options.custom_minimum_size = Vector2(40.0, 0.0)
	for index: int in names.size():
		options.add_icon_item(AppTheme.icon(StringName(icons[index])), names[index], index)
	AppTheme.tint_item_icons(options)
	options.item_selected.connect(func(_index: int) -> void: _edit(at))
	return options


func _icon_button(row: HBoxContainer, button_name: String, icon: StringName, tip: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.name = button_name
	button.icon = AppTheme.icon(icon)
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	row.add_child(button)


func _report(text: String) -> void:
	if not text.is_empty():
		problem.emit(text)
