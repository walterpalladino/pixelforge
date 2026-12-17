class_name CanvasCommand
extends Command
## A change to the whole canvas: size, pixel aspect, preset and every layer's
## picture, as for resize, flip and rotate. Keeps both states, compressed.

const COMPRESSION: FileAccess.CompressionMode = FileAccess.COMPRESSION_ZSTD


## One state of the canvas.
class State:
	extends RefCounted
	var size: Vector2i
	var pixel_aspect: float
	var preset_id: StringName
	## Each layer's bytes, bottom first, compressed.
	var layers: Array[PackedByteArray] = []
	var raw_size: int
	## The target's per-cell flags (M7-07; empty for none) and their cell size.
	var flags: PackedByteArray = PackedByteArray()
	var flag_cell: Vector2i = Vector2i.ZERO

	static func of(document: Document) -> State:
		var state: State = State.new()
		state.size = document.size
		state.pixel_aspect = document.pixel_aspect
		state.preset_id = document.preset_id
		state.raw_size = document.size.x * document.size.y * 2
		state.flags = document.target_flags
		state.flag_cell = document.target_flag_cell
		for layer: Layer in document.get_layers():
			state.layers.append(layer.get_image().get_data().compress(COMPRESSION))
		return state

	func pictures() -> Array[Image]:
		var result: Array[Image] = []
		for packed: PackedByteArray in layers:
			result.append(Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT,
				packed.decompress(raw_size, COMPRESSION)))
		return result

	func weight() -> int:
		var total: int = 64
		for packed: PackedByteArray in layers:
			total += packed.size()
		return total


var _document: Document
var _before: State
var _after: State
var _label: String


## `after` is the state the command leads to; the document is still as before.
func _init(document: Document, after: State, what: String) -> void:
	_document = document
	_before = State.of(document)
	_after = after
	_label = what


## The state after a change to every layer picture, keeping the rest of the
## document's canvas settings unless given.
static func state_after(document: Document, pictures: Array[Image], pixel_aspect: float,
		preset_id: StringName) -> State:
	var state: State = State.new()
	state.size = pictures[0].get_size() if not pictures.is_empty() else document.size
	state.pixel_aspect = pixel_aspect
	state.preset_id = preset_id
	state.raw_size = state.size.x * state.size.y * 2
	for picture: Image in pictures:
		state.layers.append(picture.get_data().compress(COMPRESSION))
	return state


func apply() -> void:
	_restore(_after)


func revert() -> void:
	_restore(_before)


func weight() -> int:
	return _before.weight() + _after.weight()


func label() -> String:
	return _label


func _restore(state: State) -> void:
	_document.set_canvas(state.size, state.pictures())
	_document.pixel_aspect = state.pixel_aspect
	_document.preset_id = state.preset_id
	_document.set_target_flags(state.flag_cell, state.flags)
