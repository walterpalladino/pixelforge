class_name ScreenPermission
extends RefCounted
## macOS's Screen Recording permission, which Godot's colour picker needs for its
## eyedropper (the pipette button: picking a colour from the screen). Without it,
## Godot puts a "Screen Recording permission missing!" link under the picker's hex
## value; PixelForge hides that link in every picker (hide_notice()) and says it
## once, more plainly, in a warning of its own (ScreenPermissionDialog).
##
## Godot shows the link when this permission is not among OS.get_granted_permissions(),
## and so does missing(). macOS gives the permission to the app that started
## PixelForge: PixelForge itself, or Godot (or the terminal) while developing.

const PERMISSION: String = "macos.permission.RECORD_SCREEN"

## Tests: true makes missing() say so on any system.
static var assume_missing: bool = false


## Whether macOS has not allowed Screen Recording. Always false elsewhere.
static func missing() -> bool:
	if assume_missing:
		return true
	return OS.get_name() == "macOS" and not OS.get_granted_permissions().has(PERMISSION)


## Asks macOS for the permission: it opens System Settings at Screen Recording.
## It takes effect after PixelForge restarts.
static func request() -> void:
	OS.request_permission(PERMISSION)


## Hides Godot's own permission link in `picker`, now and whenever the picker
## shows it again. The link is the picker's one LinkButton; its row is hidden.
static func hide_notice(picker: ColorPicker) -> void:
	for link: Node in picker.find_children("*", "LinkButton", true, false):
		var row: Control = link.get_parent() as Control
		if row == null or row == picker:
			row = link as Control
		row.hide()
		var keep_hidden: Callable = func() -> void:
			if row.visible:
				_rehide.call_deferred(row)
		if not row.visibility_changed.is_connected(keep_hidden):
			row.visibility_changed.connect(keep_hidden)


## Hides the row again, and gives back the width it took: its long text widened
## the picker's dialog (the Palette) or popup, and a window does not shrink by
## itself. It is centred again, as when it opened.
static func _rehide(row: Control) -> void:
	if not is_instance_valid(row) or not row.visible:
		return
	row.hide()
	var window: Window = row.get_window()
	if window == null or window == row.get_tree().root:
		return
	window.reset_size()
	window.move_to_center()


## The row hide_notice() hides, for tests; null when the picker has no link (not
## on macOS builds of Godot, or a later Godot without it).
static func notice_of(picker: ColorPicker) -> Control:
	for link: Node in picker.find_children("*", "LinkButton", true, false):
		var row: Control = link.get_parent() as Control
		return row if row != null and row != picker else link as Control
	return null
