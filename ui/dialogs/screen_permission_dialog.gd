class_name ScreenPermissionDialog
extends AcceptDialog
## Says, when the Palette opens, that macOS has not allowed Screen Recording, so the
## colour picker's eyedropper cannot read the screen (ScreenPermission). Shown at
## most once a session, and never again once "Don't show this again" is ticked
## (AppSettings.screen_recording_warning, saved at once; Preferences > Interface
## turns it back on). "Open System Settings" asks macOS for the permission.

## The warning, a paragraph each (the pixel font has no line break).
const TEXT: PackedStringArray = [
	"macOS has not allowed PixelForge to record the screen.",
	"The colour picker's eyedropper (the pipette beside the colour) needs it to pick a colour "
		+ "from the screen. Everything else works without it.",
	"To allow it: System Settings > Privacy & Security > Screen & System Audio Recording, "
		+ "turn PixelForge on (Godot, when it runs from the Godot editor), then restart PixelForge.",
]

## Whether it was shown this session.
var shown: bool = false

var _dont_show: CheckBox = CheckBox.new()


func _init() -> void:
	title = "Screen Recording"
	ok_button_text = "OK"
	exclusive = false
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	for paragraph: String in TEXT:
		var text: Label = Label.new()
		text.text = paragraph
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size = Vector2(320.0, 0.0)
		column.add_child(text)
	_dont_show.name = "DontShowAgain"
	_dont_show.text = "Don't show this again"
	column.add_child(_dont_show)
	add_button("Open System Settings", true, &"open_settings")
	custom_action.connect(func(action: StringName) -> void:
		if action == &"open_settings":
			ScreenPermission.request())
	visibility_changed.connect(func() -> void:
		if not visible:
			_keep_choice())


## Shows the warning when the permission is missing, the user still wants it and
## it was not shown this session. Whether it was shown.
func offer() -> bool:
	if shown or not AppSettings.screen_recording_warning or not ScreenPermission.missing():
		return false
	shown = true
	_dont_show.button_pressed = false
	popup_centered()
	return true


func set_dont_show_again(on: bool) -> void:
	_dont_show.button_pressed = on


## Ticked: the warning is off from now on, saved with the preferences.
func _keep_choice() -> void:
	if not _dont_show.button_pressed:
		return
	AppSettings.screen_recording_warning = false
	AppSettings.save_file()
