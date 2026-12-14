class_name RampEditor
extends AcceptDialog
## Builds a colour ramp (see Ramp) and writes it into a run of palette entries.
## The preview shows the entries now and the ramp that would replace them; Write
## makes it one undo step.

var ramp: Ramp:
	get:
		return _ramp
## The last refusal or result.
var status: String:
	get:
		return _status.text

var _session: EditorSession = null
var _document: Document = null
var _ramp: Ramp = Ramp.new()
var _start: SpinBox = SpinBox.new()
var _base: ColorPickerButton = ColorPickerButton.new()
var _steps: SpinBox = SpinBox.new()
var _base_step: SpinBox = SpinBox.new()
var _hue_shift: SpinBox = SpinBox.new()
var _darkest: SpinBox = SpinBox.new()
var _lightest: SpinBox = SpinBox.new()
var _saturation: SpinBox = SpinBox.new()
var _now: SwatchStrip = SwatchStrip.new()
var _preview: SwatchStrip = SwatchStrip.new()
var _status: Label = Label.new()
var _write: Button = Button.new()


func _init() -> void:
	title = "Ramp"
	ok_button_text = "Close"
	exclusive = false
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var fields: GridContainer = GridContainer.new()
	fields.columns = 2
	column.add_child(fields)

	_field(fields, "First entry", _start, 0, 255, "")
	var base_row: HBoxContainer = HBoxContainer.new()
	_base.custom_minimum_size = Vector2(60.0, 0.0)
	_base.edit_alpha = false
	_base.get_picker().edit_intensity = false
	_base.color_changed.connect(func(color: Color) -> void:
		_ramp.base = color
		_update_preview())
	base_row.add_child(_base)
	var take: Button = Button.new()
	take.name = "FromEntry"
	take.text = "From entry"
	take.tooltip_text = "Use the colour of the first entry"
	take.pressed.connect(_take_base_from_entry)
	base_row.add_child(take)
	fields.add_child(_label("Base colour"))
	fields.add_child(base_row)
	_field(fields, "Steps", _steps, Ramp.MIN_STEPS, Ramp.MAX_STEPS, "")
	_field(fields, "Base at step", _base_step, 1, Ramp.MAX_STEPS, "")
	_field(fields, "Hue shift", _hue_shift, 0, 60, "° per step")
	_field(fields, "Darkest", _darkest, 0, 100, "%")
	_field(fields, "Lightest", _lightest, 0, 100, "%")
	_field(fields, "End saturation", _saturation, 0, 100, "%")
	_steps.value = _ramp.steps
	_base_step.value = _ramp.get_base_step() + 1
	_hue_shift.value = _ramp.hue_shift
	_darkest.value = roundi(_ramp.darkest * 100.0)
	_lightest.value = roundi(_ramp.lightest * 100.0)
	_saturation.value = roundi(_ramp.end_saturation * 100.0)
	_start.value_changed.connect(func(_value: float) -> void: _update_preview())
	_steps.value_changed.connect(_on_steps_changed)
	_base_step.value_changed.connect(func(value: float) -> void:
		_ramp.base_step = roundi(value) - 1
		_update_preview())
	_hue_shift.value_changed.connect(func(value: float) -> void:
		_ramp.hue_shift = value
		_update_preview())
	_darkest.value_changed.connect(func(value: float) -> void:
		_ramp.darkest = value / 100.0
		_update_preview())
	_lightest.value_changed.connect(func(value: float) -> void:
		_ramp.lightest = value / 100.0
		_update_preview())
	_saturation.value_changed.connect(func(value: float) -> void:
		_ramp.end_saturation = value / 100.0
		_update_preview())

	column.add_child(_label("Entries now"))
	_now.name = "Now"
	column.add_child(_now)
	column.add_child(_label("Ramp"))
	_preview.name = "Preview"
	column.add_child(_preview)
	_write.name = "Write"
	_write.text = "Write to palette"
	_write.pressed.connect(write)
	column.add_child(_write)
	_status.name = "Status"
	_status.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4))
	column.add_child(_status)


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	_on_document_changed()


## Starts a ramp at entry `first`, based on that entry's colour.
func prepare(first: int) -> void:
	_start.max_value = _palette().size() - 1
	_start.value = clampi(first, 0, _palette().size() - 1)
	_take_base_from_entry()
	_status.text = ""


func set_start(first: int) -> void:
	_start.value = first


func set_steps(count: int) -> void:
	_steps.value = count


func set_base(color: Color) -> void:
	_base.color = color
	_ramp.base = color
	_update_preview()


## The colours the entries hold now, and the ramp shown, for tests.
func get_now() -> PackedColorArray:
	return _now.colors


func get_preview() -> PackedColorArray:
	return _preview.colors


## Writes the previewed ramp into the palette.
func write() -> void:
	var problem: String = _session.write_ramp(roundi(_start.value), _ramp.colors())
	_status.text = problem if not problem.is_empty() else "Ramp written."
	_update_preview()


func _palette() -> Palette:
	return _session.document.get_palette()


func _on_document_changed() -> void:
	if _document != null:
		_document.palette_changed.disconnect(_update_preview)
	_document = _session.document
	_document.palette_changed.connect(_update_preview)
	prepare(0)


func _on_steps_changed(value: float) -> void:
	_ramp.steps = roundi(value)
	_base_step.max_value = _ramp.steps
	# Keep the base in the middle while it was there.
	_ramp.base_step = -1
	_base_step.set_value_no_signal(_ramp.get_base_step() + 1)
	_update_preview()


func _take_base_from_entry() -> void:
	set_base(_palette().get_color(roundi(_start.value)))


func _update_preview() -> void:
	var palette: Palette = _palette()
	var first: int = roundi(_start.value)
	var now: PackedColorArray = PackedColorArray()
	for at: int in range(first, mini(first + _ramp.steps, palette.size())):
		now.append(palette.get_color(at))
	_now.colors = now
	var shown: PackedColorArray = _ramp.colors()
	for at: int in shown.size():
		shown[at] = Palette.snap(shown[at], palette.bit_depth)
	_preview.colors = shown
	var fits: bool = first + _ramp.steps <= palette.size()
	_write.disabled = palette.locked or not fits
	_write.tooltip_text = EditorSession.PROBLEM_LOCKED if palette.locked else \
		("" if fits else "The ramp runs past the end of the palette.")


func _field(grid: GridContainer, text: String, spin: SpinBox, low: int, high: int, unit: String) -> void:
	grid.add_child(_label(text))
	spin.min_value = low
	spin.max_value = high
	spin.rounded = true
	spin.suffix = unit
	grid.add_child(spin)


func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	return label
