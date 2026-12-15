class_name PreferencesDialog
extends ConfirmationDialog
## Edit > Preferences. Changes show at once (`previewed`); OK keeps them, Cancel
## goes back to what was set before.

## A setting moved; not saved yet.
signal previewed

const WIDTH: float = 360.0

var _pan_speed: HSlider = HSlider.new()
var _pan_speed_text: Label = Label.new()


func _init() -> void:
	title = "Preferences"
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(WIDTH, 0.0)
	add_child(column)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	var label: Label = Label.new()
	label.text = "Trackpad scroll speed"
	row.add_child(label)
	_pan_speed.name = "PanSpeed"
	_pan_speed.min_value = AppSettings.PAN_SPEED_MIN * 100.0
	_pan_speed.max_value = AppSettings.PAN_SPEED_MAX * 100.0
	_pan_speed.step = 5.0
	_pan_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pan_speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pan_speed.tooltip_text = "How far two-finger scrolling on a trackpad or Magic Mouse moves the canvas. " \
		+ "Dragging to pan always follows the pointer."
	row.add_child(_pan_speed)
	_pan_speed_text.name = "PanSpeedText"
	_pan_speed_text.custom_minimum_size = Vector2(56.0, 0.0)
	_pan_speed_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_pan_speed_text)
	var note: Label = Label.new()
	note.text = "100 % is the standard speed."
	column.add_child(note)
	_pan_speed.value_changed.connect(func(_value: float) -> void:
		_show_values()
		previewed.emit())
	confirmed.connect(_keep)
	canceled.connect(_restore)


## Fills the dialog from AppSettings; call before showing it.
func prepare() -> void:
	_pan_speed.set_value_no_signal(AppSettings.pan_speed * 100.0)
	_show_values()
	reset_size()


## The pan speed shown, 1 being the standard speed.
func get_pan_speed() -> float:
	return _pan_speed.value / 100.0


func set_pan_speed(speed: float) -> void:
	_pan_speed.value = speed * 100.0


func _show_values() -> void:
	_pan_speed_text.text = "%d %%" % roundi(_pan_speed.value)


func _keep() -> void:
	AppSettings.pan_speed = get_pan_speed()
	AppSettings.save_file()


func _restore() -> void:
	_pan_speed.set_value_no_signal(AppSettings.pan_speed * 100.0)
	_show_values()
	previewed.emit()
