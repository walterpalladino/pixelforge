class_name EyedropperTool
extends Tool
## Picks the palette index under the pointer: the left button sets the primary
## index, the right button the secondary. It reads the raw index of the top visible
## opaque pixel, never the cycled colour on screen. Also used while Alt is held
## with any other tool. Picking changes no pixels and makes no undo step.

var _session: EditorSession = null
var _button: Tool.Ink = Tool.Ink.PRIMARY


func _init() -> void:
	id = &"eyedropper"
	label = "Eyedropper"
	key = KEY_I


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	_session = session
	_button = button
	_pick(pixel)


func drag(pixel: Vector2i) -> void:
	if _session != null:
		_pick(pixel)


func release(pixel: Vector2i) -> void:
	drag(pixel)
	_session = null


func cancel() -> void:
	_session = null


## Picking changes no pixels, so a floating selection can stay.
func keeps_float() -> bool:
	return true


## The index of the top visible opaque pixel at `pixel`, or -1 if every visible
## layer is transparent there. Reference layers hold no indices and are skipped.
static func index_at(document: Document, pixel: Vector2i) -> int:
	for at: int in range(document.layer_count() - 1, -1, -1):
		var layer: Layer = document.get_layer(at)
		if layer.visible and layer.kind != Layer.Kind.REFERENCE and layer.has_point(pixel.x, pixel.y) \
				and layer.is_opaque(pixel.x, pixel.y):
			return layer.get_index(pixel.x, pixel.y)
	return -1


func _pick(pixel: Vector2i) -> void:
	var document: Document = _session.document
	var at: Vector2i = Wrap.point(pixel, document.size) if _session.tile_mode else pixel
	var index: int = index_at(document, at)
	if index < 0:
		return
	if _button == Tool.Ink.PRIMARY:
		document.primary_index = index
	else:
		document.secondary_index = index
