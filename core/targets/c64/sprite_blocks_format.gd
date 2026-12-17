class_name SpriteBlocksFormat
extends SpritePadFormat
## The sprites alone (M7-12), as a program includes them: 64 bytes each, laid
## out as in SpritePad files (SpritePadFormat), with no header, so the
## multicolours and background are left to the program. Written only: a file of
## blocks says nothing to tell it from any other data.


func _init() -> void:
	super()
	id = &"sprite_blocks"
	name = "Sprite blocks (raw)"
	extension = "bin"


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var view: CellSlotsView = SpritePadFormat.view_of(mode)
	return SpritePadFormat.sprites(shown, mode, view, view.shared_of(shown))


func can_read() -> bool:
	return false


func recognizes(_bytes: PackedByteArray, _file_extension: String) -> bool:
	return false
