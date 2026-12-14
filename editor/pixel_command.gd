class_name PixelCommand
extends Command
## A change to a layer's pixels: the bytes of the dirty rectangle before and after.
## Both are stored compressed (zstd), so long strokes and big fills stay cheap and
## the undo budget holds many steps.

const COMPRESSION: FileAccess.CompressionMode = FileAccess.COMPRESSION_ZSTD
## What a command costs beyond its bytes.
const OVERHEAD: int = 64

var layer: Layer:
	get:
		return _layer
var rect: Rect2i:
	get:
		return _rect

var _layer: Layer
var _rect: Rect2i
var _label: String
var _raw_size: int
var _before: PackedByteArray
var _after: PackedByteArray


func _init(changed_layer: Layer, changed_rect: Rect2i, before: Image, after: Image, what: String) -> void:
	_layer = changed_layer
	_rect = changed_rect
	_label = what
	_raw_size = before.get_data().size()
	_before = before.get_data().compress(COMPRESSION)
	_after = after.get_data().compress(COMPRESSION)


## The command for what changed in `rect` since `snapshot` (a copy of the layer's
## picture taken before the change), or null if nothing changed there.
static func since(changed_layer: Layer, snapshot: Image, changed_rect: Rect2i, what: String) -> PixelCommand:
	var inside: Rect2i = changed_rect.intersection(Rect2i(Vector2i.ZERO, changed_layer.get_size()))
	if not inside.has_area():
		return null
	var before: Image = IndexImage.read_rect(snapshot, inside)
	var after: Image = IndexImage.read_rect(changed_layer.get_image(), inside)
	if IndexImage.same(before, after):
		return null
	return PixelCommand.new(changed_layer, inside, before, after, what)


func apply() -> void:
	_write(_after)


func revert() -> void:
	_write(_before)


func weight() -> int:
	return _before.size() + _after.size() + OVERHEAD


func label() -> String:
	return _label


func _write(packed: PackedByteArray) -> void:
	var part: Image = Image.create_from_data(_rect.size.x, _rect.size.y, false, IndexImage.FORMAT,
		packed.decompress(_raw_size, COMPRESSION))
	IndexImage.write_rect(_layer.get_image(), part, _rect.position)
	_layer.mark_changed(_rect)
