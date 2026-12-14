class_name MainScreen
extends Control
## The editor's one window. For now it only sets the window up: the docks and the
## canvas come in later milestones.

## Smallest window the docks are laid out for, in screen pixels before UI scaling.
const MIN_WINDOW_SIZE: Vector2i = Vector2i(1280, 720)
## UI scale limits; the user's preference arrives with the preferences (M6-07).
const MIN_UI_SCALE: float = 1.0
const MAX_UI_SCALE: float = 2.0


func _ready() -> void:
	var window: Window = get_window()
	window.min_size = MIN_WINDOW_SIZE
	window.content_scale_factor = ui_scale_for(DisplayServer.screen_get_scale(window.current_screen))


## The UI scale for a screen's scale factor (2.0 on a Retina display), kept within
## what the UI supports.
static func ui_scale_for(screen_scale: float) -> float:
	return clampf(screen_scale, MIN_UI_SCALE, MAX_UI_SCALE)
