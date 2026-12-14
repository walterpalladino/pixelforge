class_name LayersCommand
extends Command
## A change to the layer list: add, duplicate, delete, reorder, merge, flatten. It
## keeps the list before and after (so removed layers stay alive for undo) and the
## pictures of layers whose pixels the operation changed (merging), compressed.

const COMPRESSION: FileAccess.CompressionMode = FileAccess.COMPRESSION_ZSTD
const OVERHEAD: int = 64


## A layer's picture before and after the operation.
class PictureChange:
	extends RefCounted
	var layer: Layer
	var before: PackedByteArray
	var after: PackedByteArray
	var raw_size: int

	func _init(changed: Layer, old_picture: Image, new_picture: Image) -> void:
		layer = changed
		raw_size = old_picture.get_data().size()
		before = old_picture.get_data().compress(COMPRESSION)
		after = new_picture.get_data().compress(COMPRESSION)

	func picture(packed: PackedByteArray) -> Image:
		var size: Vector2i = layer.get_size()
		return Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT,
			packed.decompress(raw_size, COMPRESSION))


## The layer to make active once the change is applied, or reverted.
var active_after: Layer:
	get:
		return _active_after
var active_before: Layer:
	get:
		return _active_before

var _document: Document
var _before: Array[Layer]
var _after: Array[Layer]
var _pictures: Array[PictureChange] = []
var _label: String
var _active_before: Layer
var _active_after: Layer


## The document still shows the list before; apply() moves to `after`.
func _init(document: Document, after: Array[Layer], what: String, active_then: Layer, active_now: Layer) -> void:
	_document = document
	_before = document.get_layers()
	_after = after.duplicate()
	_label = what
	_active_before = active_now
	_active_after = active_then


## Also changes `layer`'s picture to `picture` when applied.
func change_picture(layer: Layer, picture: Image) -> void:
	_pictures.append(PictureChange.new(layer, layer.get_image(), picture))


func apply() -> void:
	_document.set_layers(_after)
	for change: PictureChange in _pictures:
		change.layer.set_image(change.picture(change.after))


func revert() -> void:
	for change: PictureChange in _pictures:
		change.layer.set_image(change.picture(change.before))
	_document.set_layers(_before)


## Layers on only one side of the change are kept whole, uncompressed.
func weight() -> int:
	var total: int = OVERHEAD
	for change: PictureChange in _pictures:
		total += change.before.size() + change.after.size()
	for layer: Layer in _before + _after:
		if not (_before.has(layer) and _after.has(layer)):
			var size: Vector2i = layer.get_size()
			total += size.x * size.y * 2
			if layer.reference_image != null:
				total += layer.reference_image.get_data().size()
	return total


func label() -> String:
	return _label
