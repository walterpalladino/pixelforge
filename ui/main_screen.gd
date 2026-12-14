class_name MainScreen
extends Control
## The editor's one window. For now: window setup, the canvas area showing a new
## document, the tools and undo. Docks and menus come in later milestones.

## Smallest window the docks are laid out for, in screen pixels before UI scaling.
const MIN_WINDOW_SIZE: Vector2i = Vector2i(1280, 720)
## UI scale limits; the user's preference arrives with the preferences (M6-07).
const MIN_UI_SCALE: float = 1.0
const MAX_UI_SCALE: float = 2.0

var canvas_area: CanvasArea:
	get:
		return _canvas_area
var session: EditorSession:
	get:
		return _session

var _canvas_area: CanvasArea = CanvasArea.new()
var _session: EditorSession = EditorSession.new(Document.create(Document.DEFAULT_SIZE))


func _ready() -> void:
	var window: Window = get_window()
	window.min_size = MIN_WINDOW_SIZE
	window.content_scale_factor = ui_scale_for(DisplayServer.screen_get_scale(window.current_screen))
	_canvas_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas_area)
	_canvas_area.set_document(_session.document)
	_canvas_area.pointer_pressed.connect(_on_pointer_pressed)
	_canvas_area.pointer_dragged.connect(_session.drag)
	_canvas_area.pointer_released.connect(_on_pointer_released)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and handle_key(key):
		get_viewport().set_input_as_handled()


## Runs the shortcut for a key press. Whether the key was used.
func handle_key(key: InputEventKey) -> bool:
	match Shortcuts.action_for(key):
		Shortcuts.UNDO:
			_session.undo()
			return true
		Shortcuts.REDO:
			_session.redo()
			return true
		Shortcuts.CANCEL:
			_session.tools.cancel()
			return true
	return Shortcuts.is_plain(key) and _session.tools.select_by_key(key.keycode)


## The UI scale for a screen's scale factor (2.0 on a Retina display), kept within
## what the UI supports.
static func ui_scale_for(screen_scale: float) -> float:
	return clampf(screen_scale, MIN_UI_SCALE, MAX_UI_SCALE)


## Left paints with the primary index, right with the secondary.
static func ink_for(button: MouseButton) -> Tool.Ink:
	return Tool.Ink.SECONDARY if button == MOUSE_BUTTON_RIGHT else Tool.Ink.PRIMARY


func _on_pointer_pressed(pixel: Vector2i, button: MouseButton) -> void:
	_session.press(pixel, ink_for(button))


func _on_pointer_released(pixel: Vector2i, button: MouseButton) -> void:
	_session.release(pixel, ink_for(button))
