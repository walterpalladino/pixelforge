class_name MoveTool
extends Tool
## Move (M): drags the selected pixels of the active layer. The first drag lifts
## them into a floating selection; later drags move the float. With nothing
## selected it moves the whole layer. The float stays until it is committed
## (Enter, or using another tool) or cancelled (Esc).

var _session: EditorSession = null
var _grabbed_at: Vector2i = Vector2i.ZERO
var _float_start: Vector2i = Vector2i.ZERO


func _init() -> void:
	id = &"move"
	label = "Move"
	key = KEY_M


func keeps_float() -> bool:
	return true


func press(session: EditorSession, pixel: Vector2i, _button: Tool.Ink) -> void:
	if not session.is_floating() and not session.lift_selection().is_empty():
		return
	_session = session
	_grabbed_at = pixel
	_float_start = session.floating.position


func drag(pixel: Vector2i) -> void:
	if _session != null and _session.is_floating():
		_session.move_float(_float_start + pixel - _grabbed_at)


func release(pixel: Vector2i) -> void:
	drag(pixel)
	_session = null


## Puts the float back where this drag found it.
func cancel() -> void:
	if _session != null and _session.is_floating():
		_session.move_float(_float_start)
	_session = null


func is_busy() -> bool:
	return _session != null
