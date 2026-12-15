class_name PlaybackBar
extends PanelContainer
## Playback controls at the bottom (M3-14): cycling on/off (Tab), rewind, step
## back, play/pause, step on, a scrub slider over one loop, and the time in the
## loop out of the loop length. The loop is the least common multiple of every
## range in use and of the palette blend (CycleMath.loop_length()).

## Scrub range when nothing animates.
const IDLE_SECONDS: float = 10.0

var _session: EditorSession = null
var _document: Document = null
var _clock: CycleClock = null
var _loop_seconds: float = 0.0
var _cycling: Button = Button.new()
var _rewind: Button = Button.new()
var _back: Button = Button.new()
var _play: Button = Button.new()
var _forward: Button = Button.new()
var _scrub: HSlider = HSlider.new()
var _time: Label = Label.new()


func _init() -> void:
	name = "PlaybackBar"
	theme_type_variation = &"Strip"
	var row: HBoxContainer = HBoxContainer.new()
	add_child(row)
	_button(row, _cycling, "Cycling", &"cycling", "Colour cycling on or off (Tab)")
	_cycling.toggle_mode = true
	_cycling.toggled.connect(func(on: bool) -> void: _clock.enabled = on)
	row.add_child(VSeparator.new())
	_button(row, _rewind, "Rewind", &"rewind", "Back to the start (time 0)")
	_rewind.pressed.connect(func() -> void: _clock.rewind())
	_button(row, _back, "StepBack", &"step_back", "One frame back")
	_back.pressed.connect(func() -> void: _clock.step_frame(-1))
	_button(row, _play, "Play", &"play", "Play or pause")
	_play.pressed.connect(func() -> void: _clock.toggle_playing())
	_button(row, _forward, "StepForward", &"step_forward", "One frame on")
	_forward.pressed.connect(func() -> void: _clock.step_frame(1))
	_scrub.name = "Scrub"
	_scrub.step = 1.0 / CycleMath.FRAME_RATE
	_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scrub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scrub.focus_mode = Control.FOCUS_NONE
	_scrub.tooltip_text = "Scrub through the loop"
	_scrub.value_changed.connect(scrub)
	row.add_child(_scrub)
	_time.name = "Time"
	_time.custom_minimum_size = Vector2(150.0, 0.0)
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_time)


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	_on_document_changed()


func set_clock(clock: CycleClock) -> void:
	_clock = clock
	clock.time_changed.connect(func(_t: float) -> void: _show_time())
	clock.playing_changed.connect(func(_on: bool) -> void: _show_state())
	clock.enabled_changed.connect(func(_on: bool) -> void: _show_state())
	_show_state()


## Pauses and moves the clock to `t` seconds.
func scrub(t: float) -> void:
	_clock.pause()
	_clock.time = maxf(0.0, t)


## Seconds in one loop of everything that animates, or 0 when nothing does.
func get_loop_seconds() -> float:
	return _loop_seconds


func get_time_text() -> String:
	return _time.text


func get_button(button_name: String) -> Button:
	return find_child(button_name, true, false) as Button


func _on_document_changed() -> void:
	if _document != null:
		_document.ranges_changed.disconnect(_update_loop)
		_document.blend_changed.disconnect(_update_loop)
		_document.layers_changed.disconnect(_update_loop)
		_document.layer_ranges_changed.disconnect(_on_layer_changed)
		_document.layer_properties_changed.disconnect(_on_layer_changed)
	_document = _session.document
	# Everything that can change which ranges animate, or the blend.
	_document.ranges_changed.connect(_update_loop)
	_document.blend_changed.connect(_update_loop)
	_document.layers_changed.connect(_update_loop)
	_document.layer_ranges_changed.connect(_on_layer_changed)
	_document.layer_properties_changed.connect(_on_layer_changed)
	_update_loop()


func _on_layer_changed(_layer: Layer) -> void:
	_update_loop()


func _update_loop() -> void:
	var loop: CycleMath.LoopLength = CycleMath.loop_length(CycleMath.ranges_in_use(_document),
		CycleMath.blend_seconds(_document))
	_loop_seconds = float(loop.frames) / CycleMath.FRAME_RATE if loop.frames > 1 else 0.0
	_scrub.max_value = _loop_seconds if _loop_seconds > 0.0 else IDLE_SECONDS
	_scrub.tooltip_text = "Scrub through the loop" if loop.warning().is_empty() else loop.warning()
	_show_time()


func _show_state() -> void:
	if _clock == null:
		return
	_play.icon = AppTheme.icon(&"pause" if _clock.playing else &"play")
	_play.tooltip_text = "Pause" if _clock.playing else "Play"
	_cycling.set_pressed_no_signal(_clock.enabled)
	_show_time()


func _show_time() -> void:
	if _clock == null or _document == null:
		return
	var t: float = _clock.time
	if _loop_seconds > 0.0:
		var in_loop: float = fposmod(t, _loop_seconds)
		_scrub.set_value_no_signal(in_loop)
		_time.text = "%.2f / %.2f s" % [in_loop, _loop_seconds]
	else:
		_scrub.set_value_no_signal(minf(t, IDLE_SECONDS))
		_time.text = "%.2f s, no loop" % t


func _button(row: HBoxContainer, button: Button, button_name: String, icon: StringName, tip: String) -> void:
	button.name = button_name
	button.icon = AppTheme.icon(icon)
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	row.add_child(button)
