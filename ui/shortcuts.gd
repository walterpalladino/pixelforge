class_name Shortcuts
extends RefCounted
## Fixed shortcuts until the rebindable action registry arrives (M6-05).
## Ctrl means Cmd on macOS.

const NONE: StringName = &""
const UNDO: StringName = &"undo"
const REDO: StringName = &"redo"
const CANCEL: StringName = &"cancel"
const NEW: StringName = &"new"
const OPEN: StringName = &"open"
const SAVE: StringName = &"save"
const SAVE_AS: StringName = &"save_as"
const SWAP_COLORS: StringName = &"swap_colors"
## Colour cycling on or off for the whole document (Tab).
const TOGGLE_CYCLING: StringName = &"toggle_cycling"
const SELECT_ALL: StringName = &"select_all"
const DESELECT: StringName = &"deselect"
const INVERT_SELECTION: StringName = &"invert_selection"
const CUT: StringName = &"cut"
const COPY: StringName = &"copy"
const PASTE: StringName = &"paste"
## Clears the selected pixels (Delete or Backspace).
const DELETE: StringName = &"delete"
## Captures the selection as the custom brush (Ctrl+B).
const MAKE_BRUSH: StringName = &"make_brush"
## Drops the floating selection where it is (Enter).
const COMMIT: StringName = &"commit"


## The action a key press asks for, or NONE. Tool keys are not included: the
## ToolManager knows those.
static func action_for(event: InputEventKey) -> StringName:
	if not event.pressed:
		return NONE
	var command: bool = event.is_command_or_control_pressed()
	if command and event.keycode == KEY_Z:
		return REDO if event.shift_pressed else UNDO
	if command and event.keycode == KEY_Y and not event.shift_pressed:
		return REDO
	if command and not event.echo and not event.shift_pressed:
		match event.keycode:
			KEY_N:
				return NEW
			KEY_O:
				return OPEN
			KEY_S:
				return SAVE
	if command and not event.echo and not event.shift_pressed:
		match event.keycode:
			KEY_A:
				return SELECT_ALL
			KEY_D:
				return DESELECT
			KEY_X:
				return CUT
			KEY_C:
				return COPY
			KEY_V:
				return PASTE
			KEY_B:
				return MAKE_BRUSH
	if command and not event.echo and event.shift_pressed and event.keycode == KEY_S:
		return SAVE_AS
	if command and not event.echo and event.shift_pressed and event.keycode == KEY_I:
		return INVERT_SELECTION
	if (event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE) and is_plain(event):
		return DELETE
	if (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and is_plain(event):
		return COMMIT
	if event.keycode == KEY_ESCAPE and not event.echo:
		return CANCEL
	if event.keycode == KEY_X and is_plain(event):
		return SWAP_COLORS
	if event.keycode == KEY_TAB and is_plain(event):
		return TOGGLE_CYCLING
	return NONE


## Whether a key press carries no modifier, as single-key tool keys need.
static func is_plain(event: InputEventKey) -> bool:
	return event.pressed and not event.echo and not event.shift_pressed and not event.alt_pressed \
		and not event.ctrl_pressed and not event.meta_pressed
