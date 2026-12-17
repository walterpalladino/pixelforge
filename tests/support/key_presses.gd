class_name KeyPresses
extends RefCounted
## Key presses for tests, and the action a main screen gives them.


## A key press; `command` is Cmd on macOS, Ctrl elsewhere.
static func key(keycode: Key, command: bool = false, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.command_or_control_autoremap = command
	event.shift_pressed = shift
	return event


## The id of the action the press asks for, or "" for none.
static func action_of(screen: MainScreen, event: InputEventKey) -> String:
	var action: Actions.Action = screen.actions.for_key(event)
	return String(action.id) if action != null else ""
