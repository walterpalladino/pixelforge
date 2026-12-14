class_name PaletteBlendDialog
extends AcceptDialog
## The palette set and the blend timeline (time of day, M3-08..10).
##
## Left: the document's palettes. Picking one makes it the active palette (the one
## the strip and the palette editor show and edit); Add copies the active palette,
## so the new one starts with the same entries.
## Right: the timeline. Each stop holds a palette, then fades into the next; the
## last fades back into the first. The bar draws the loop and where the clock is;
## clicking it or moving the slider scrubs, Play runs the clock.
## Every change is one undo step, made through the session.

const SECONDS_WIDTH: float = 84.0

var _session: EditorSession = null
var _document: Document = null
var _clock: CycleClock = null
var _palettes: ItemList = ItemList.new()
var _name_edit: LineEdit = LineEdit.new()
var _enabled: CheckBox = CheckBox.new()
var _stops: VBoxContainer = VBoxContainer.new()
var _add_stop: Button = Button.new()
var _bar: TimelineBar = TimelineBar.new()
var _time: HSlider = HSlider.new()
var _play: Button = Button.new()
var _now: Label = Label.new()
var _loop: Label = Label.new()
var _status: Label = Label.new()

## The last refusal, or empty.
var status: String:
	get:
		return _status.text


## Draws the timeline: a block per stop (hold in the palette's mean colour, fade
## shading into the next one), the stop names and a line where the clock is.
class TimelineBar:
	extends Control

	signal scrubbed(t: float)

	var blend: PaletteBlend = null
	var time: float = 0.0:
		set(value):
			time = value
			queue_redraw()

	func _init() -> void:
		name = "Timeline"
		custom_minimum_size = Vector2(0.0, 20.0)
		mouse_filter = Control.MOUSE_FILTER_STOP

	## Seconds at a point across the bar.
	func time_at(x: float) -> float:
		if blend == null or blend.period() <= 0.0 or size.x <= 0.0:
			return 0.0
		return clampf(x / size.x, 0.0, 1.0) * blend.period()

	func _gui_input(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		var drag: InputEventMouseMotion = event as InputEventMouseMotion
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			scrubbed.emit(time_at(click.position.x))
			accept_event()
		elif drag != null and (drag.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			scrubbed.emit(time_at(drag.position.x))
			accept_event()

	func _draw() -> void:
		var ink: Color = get_theme_color(&"font_color", &"Label")
		draw_rect(Rect2(Vector2.ZERO, size), ink, false, 1.0)
		if blend == null or blend.count() == 0 or blend.period() <= 0.0:
			return
		var scale: float = size.x / blend.period()
		var stops: Array[PaletteBlend.Stop] = blend.get_stops()
		var x: float = 0.0
		var font: Font = get_theme_default_font()
		var font_size: int = get_theme_default_font_size()
		for at: int in stops.size():
			var stop: PaletteBlend.Stop = stops[at]
			var here: Color = PaletteBlendDialog.mean_color(stop.palette)
			var next: Color = PaletteBlendDialog.mean_color(stops[(at + 1) % stops.size()].palette)
			var hold_width: float = stop.hold * scale
			draw_rect(Rect2(x, 1.0, hold_width, size.y - 2.0), here)
			var fade_width: float = stop.fade * scale
			var slices: int = maxi(1, ceili(fade_width / 2.0))
			for slice: int in slices:
				var left: float = x + hold_width + fade_width * slice / slices
				draw_rect(Rect2(left, 1.0, fade_width / slices + 0.5, size.y - 2.0),
					here.lerp(next, (slice + 0.5) / slices))
			if hold_width > 12.0:
				var label: Color = Color.BLACK if here.get_luminance() > 0.5 else Color.WHITE
				var baseline: float = (size.y + font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
				draw_string(font, Vector2(x + 3.0, baseline), stop.palette.name,
					HORIZONTAL_ALIGNMENT_LEFT, hold_width - 4.0, font_size, label)
			x += hold_width + fade_width
			draw_line(Vector2(x, 0.0), Vector2(x, size.y), ink, 1.0)
		# The clock: a black-and-white line, readable over any colour.
		var cursor: float = fposmod(time, blend.period()) * scale
		draw_line(Vector2(cursor, 0.0), Vector2(cursor, size.y), Color.BLACK, 3.0)
		draw_line(Vector2(cursor, 0.0), Vector2(cursor, size.y), Color.WHITE, 1.0)


func _init() -> void:
	title = "Palette Blend"
	ok_button_text = "Close"
	exclusive = false
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	add_child(body)

	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(120.0, 0.0)
	body.add_child(left)
	left.add_child(_label("Palettes"))
	_palettes.name = "Palettes"
	_palettes.custom_minimum_size = Vector2(0.0, 96.0)
	_palettes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_palettes.tooltip_text = "Pick the palette to show and edit"
	_palettes.item_selected.connect(func(at: int) -> void: _report(_session.set_active_palette(at)))
	left.add_child(_palettes)
	var palette_buttons: HBoxContainer = HBoxContainer.new()
	left.add_child(palette_buttons)
	_button(palette_buttons, "AddPalette", "Add", "Add a copy of the active palette",
		func() -> void: _report(_session.add_palette()))
	_button(palette_buttons, "DeletePalette", "Delete", "Delete the active palette and its stops",
		func() -> void: _report(_session.remove_palette(_document.active_palette)))
	_name_edit.name = "PaletteName"
	_name_edit.placeholder_text = "Name"
	_name_edit.tooltip_text = "The active palette's name; Enter renames it"
	_name_edit.text_submitted.connect(func(text: String) -> void: rename_active(text))
	left.add_child(_name_edit)

	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size = Vector2(300.0, 0.0)
	body.add_child(right)
	_enabled.name = "Enabled"
	_enabled.text = "Blend palettes over time"
	_enabled.tooltip_text = "Off: the canvas shows the active palette alone"
	_enabled.toggled.connect(func(on: bool) -> void: _report(_session.set_blend_enabled(on)))
	right.add_child(_enabled)
	var header: HBoxContainer = HBoxContainer.new()
	var headings: PackedStringArray = ["Palette", "Hold", "Fade"]
	var widths: PackedFloat32Array = [96.0, SECONDS_WIDTH, SECONDS_WIDTH]
	for at: int in headings.size():
		var heading: Label = _label(headings[at])
		heading.custom_minimum_size = Vector2(widths[at], 0.0)
		header.add_child(heading)
	right.add_child(header)
	_stops.name = "Stops"
	right.add_child(_stops)
	_add_stop.name = "AddStop"
	_add_stop.text = "Add stop"
	_add_stop.tooltip_text = "Add the active palette at the end of the timeline"
	_add_stop.pressed.connect(func() -> void: _report(_session.add_blend_stop(_document.active_palette)))
	right.add_child(_add_stop)
	_loop.name = "Loop"
	right.add_child(_loop)
	_bar.scrubbed.connect(scrub)
	right.add_child(_bar)
	var play_row: HBoxContainer = HBoxContainer.new()
	right.add_child(play_row)
	_play.name = "Play"
	_play.text = "Play"
	_play.tooltip_text = "Run or stop the clock (cycling runs too)"
	_play.custom_minimum_size = Vector2(48.0, 0.0)
	_play.pressed.connect(func() -> void:
		if _clock != null:
			_clock.toggle_playing())
	play_row.add_child(_play)
	_time.name = "Time"
	_time.step = 0.01
	_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_time.tooltip_text = "Scrub through the loop"
	_time.value_changed.connect(scrub)
	play_row.add_child(_time)
	_now.name = "Now"
	right.add_child(_now)
	_status.name = "Status"
	right.add_child(_status)


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	_on_document_changed()


## The clock the dialog scrubs and plays (the main screen's).
func set_clock(clock: CycleClock) -> void:
	_clock = clock
	clock.time_changed.connect(func(_t: float) -> void: _show_time())
	clock.playing_changed.connect(func(on: bool) -> void: _play.text = "Pause" if on else "Play")
	_show_time()


## Moves the clock to `t` seconds into the loop.
func scrub(t: float) -> void:
	if _clock != null:
		_clock.pause()
		_clock.time = maxf(0.0, t)


func rename_active(text: String) -> void:
	_report(_session.rename_palette(_document.active_palette, text))


## The row of one stop, for tests: children Palette, Hold, Fade, Up, Down, Delete.
func get_stop_row(at: int) -> HBoxContainer:
	return _stops.get_child(at) as HBoxContainer


func stop_rows() -> int:
	return _stops.get_child_count()


func get_palette_list() -> ItemList:
	return _palettes


## What the canvas shows at the clock's time, in words.
func get_now_text() -> String:
	return _now.text


## The plain mean of a palette's colours, to stand for it on the timeline.
static func mean_color(palette: Palette) -> Color:
	var total: Color = Color(0.0, 0.0, 0.0)
	for index: int in palette.size():
		total += palette.get_color(index)
	var mean: Color = total / float(palette.size())
	mean.a = 1.0
	return mean


func _on_document_changed() -> void:
	if _document != null:
		_document.blend_changed.disconnect(_refresh)
		_document.palette_changed.disconnect(_refresh)
	_document = _session.document
	_document.blend_changed.connect(_refresh)
	_document.palette_changed.connect(_refresh)
	_status.text = ""
	_refresh()


func _refresh() -> void:
	var blend: PaletteBlend = _document.palette_blend
	_palettes.clear()
	for palette: Palette in _document.get_palettes():
		_palettes.add_item(palette.name)
	_palettes.select(_document.active_palette)
	if not _name_edit.has_focus():
		_name_edit.text = _document.get_palette().name
	_enabled.set_pressed_no_signal(blend.enabled)
	_add_stop.disabled = blend.is_full()
	# Rows are kept while their number stays, so a field being typed in keeps focus.
	var stops: Array[PaletteBlend.Stop] = blend.get_stops()
	while _stops.get_child_count() > stops.size():
		var gone: Node = _stops.get_child(_stops.get_child_count() - 1)
		_stops.remove_child(gone)
		gone.queue_free()
	while _stops.get_child_count() < stops.size():
		_stops.add_child(_make_row(_stops.get_child_count()))
	for at: int in stops.size():
		_fill_row(at, stops[at])
	_loop.text = "Loop: %.1f s" % blend.period() if blend.count() > 0 else "No stops yet: add one per palette."
	_bar.blend = blend
	_bar.queue_redraw()
	_show_time()


func _make_row(at: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Stop%d" % at
	var palette: OptionButton = OptionButton.new()
	palette.name = "Palette"
	palette.custom_minimum_size = Vector2(96.0, 0.0)
	palette.clip_text = true
	palette.item_selected.connect(func(_index: int) -> void: _edit_stop(at))
	row.add_child(palette)
	for field: String in ["Hold", "Fade"]:
		var seconds: SpinBox = SpinBox.new()
		seconds.name = field
		seconds.min_value = 0.0
		seconds.max_value = PaletteBlend.MAX_SECONDS
		seconds.step = 0.1
		seconds.suffix = "s"
		seconds.custom_minimum_size = Vector2(SECONDS_WIDTH, 0.0)
		seconds.tooltip_text = "Seconds showing this palette alone" if field == "Hold" \
			else "Seconds blending into the next stop's palette"
		seconds.value_changed.connect(func(_value: float) -> void: _edit_stop(at))
		row.add_child(seconds)
	_icon_button(row, "Up", &"layer_up", "Move the stop earlier",
		func() -> void: _report(_session.move_blend_stop(at, at - 1)))
	_icon_button(row, "Down", &"layer_down", "Move the stop later",
		func() -> void: _report(_session.move_blend_stop(at, at + 1)))
	_icon_button(row, "Delete", &"layer_delete", "Delete the stop",
		func() -> void: _report(_session.remove_blend_stop(at)))
	return row


func _fill_row(at: int, stop: PaletteBlend.Stop) -> void:
	var row: HBoxContainer = get_stop_row(at)
	var palette: OptionButton = row.get_node("Palette") as OptionButton
	palette.clear()
	for palette_at: int in _document.palette_count():
		palette.add_item(_document.get_palette_at(palette_at).name, palette_at)
	palette.select(_document.index_of_palette(stop.palette))
	(row.get_node("Hold") as SpinBox).set_value_no_signal(stop.hold)
	(row.get_node("Fade") as SpinBox).set_value_no_signal(stop.fade)
	(row.get_node("Up") as Button).disabled = at == 0
	(row.get_node("Down") as Button).disabled = at == stop_rows() - 1


func _edit_stop(at: int) -> void:
	var row: HBoxContainer = get_stop_row(at)
	_report(_session.set_blend_stop(at, (row.get_node("Palette") as OptionButton).selected,
		(row.get_node("Hold") as SpinBox).value, (row.get_node("Fade") as SpinBox).value))


func _show_time() -> void:
	if _document == null:
		return
	var blend: PaletteBlend = _document.palette_blend
	var t: float = _clock.time if _clock != null else 0.0
	var period: float = blend.period()
	_time.max_value = maxf(period, 0.01)
	_time.set_value_no_signal(fposmod(t, period) if period > 0.0 else 0.0)
	_time.editable = period > 0.0
	_bar.time = t
	var shown: PaletteBlend.Sample = blend.sample(t)
	if shown == null:
		_now.text = "Showing %s (blending is off)." % _document.get_palette().name \
			if not blend.enabled else "Showing %s (no stops)." % _document.get_palette().name
	elif shown.from == shown.to or shown.factor <= 0.0:
		_now.text = "%.2f s: %s" % [t, shown.from.name]
	else:
		_now.text = "%.2f s: %s to %s, %d%%" % [t, shown.from.name, shown.to.name, roundi(shown.factor * 100.0)]


func _report(problem: String) -> void:
	_status.text = problem


func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	return label


func _button(row: HBoxContainer, button_name: String, text: String, tip: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.name = button_name
	button.text = text
	button.tooltip_text = tip
	button.pressed.connect(action)
	row.add_child(button)


func _icon_button(row: HBoxContainer, button_name: String, icon: StringName, tip: String, action: Callable) -> void:
	var button: Button = Button.new()
	button.name = button_name
	button.icon = AppTheme.icon(icon)
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	row.add_child(button)
