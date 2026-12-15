class_name TextLayerCommand
extends Command
## A change to a Text layer: its text and the pixels drawn from it, and possibly
## its kind (converting it to a Pixel layer drops the text and keeps the pixels).

const COMPRESSION: FileAccess.CompressionMode = FileAccess.COMPRESSION_ZSTD

var _layer: Layer
var _label: String
var _kinds: Array[Layer.Kind] = []
var _styles: Array[TextStyle] = []
var _pictures: Array[PackedByteArray] = []
var _size: Vector2i


## `before` and `after` pictures are the layer's full RG8 pictures. Styles may be
## null (no text). The layer is changed by apply().
func _init(layer: Layer, kind_before: Layer.Kind, style_before: TextStyle, picture_before: Image,
		kind_after: Layer.Kind, style_after: TextStyle, picture_after: Image, what: String) -> void:
	_layer = layer
	_label = what
	_size = layer.get_size()
	_kinds = [kind_before, kind_after]
	_styles = [style_before.clone() if style_before != null else null,
		style_after.clone() if style_after != null else null]
	_pictures = [picture_before.get_data().compress(COMPRESSION), picture_after.get_data().compress(COMPRESSION)]


func changes_anything() -> bool:
	if _kinds[0] != _kinds[1] or _pictures[0] != _pictures[1]:
		return true
	if _styles[0] == null or _styles[1] == null:
		return _styles[0] != _styles[1]
	return not _styles[0].equals(_styles[1])


func apply() -> void:
	_restore(1)


func revert() -> void:
	_restore(0)


func weight() -> int:
	return _pictures[0].size() + _pictures[1].size() + 256


func label() -> String:
	return _label


func _restore(at: int) -> void:
	_layer.kind = _kinds[at]
	_layer.text_style = _styles[at].clone() if _styles[at] != null else null
	_layer.set_image(Image.create_from_data(_size.x, _size.y, false, IndexImage.FORMAT,
		_pictures[at].decompress(_size.x * _size.y * 2, COMPRESSION)))
