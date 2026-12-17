class_name TargetScreen
extends RefCounted
## One screen size of a target mode: for example the PAL or the NTSC size of an
## Amiga mode, each with its own pixel shape. Most modes have just one.

var id: StringName
## As the New dialog shows it ("PAL").
var name: String
var size: Vector2i
## Width over height of one pixel on that machine's screen (Document.pixel_aspect).
var pixel_aspect: float


func _init(screen_id: StringName, screen_name: String, screen_size: Vector2i, aspect: float = 1.0) -> void:
	id = screen_id
	name = screen_name
	size = screen_size
	pixel_aspect = aspect
