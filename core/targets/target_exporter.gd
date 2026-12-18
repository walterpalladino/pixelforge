class_name TargetExporter
extends RefCounted
## A file format of the machine itself, such as the ZX Spectrum's .scr or C64
## Koala: each profile extends this for its formats. Writing gets the picture as
## exported with what the target keeps per cell (AttributePicture: the Spectrum's
## ink, paper and FLASH) and returns the file's bytes. A format can also be read
## (M7-09): File > Import Picture opens it as a document of its mode.

var id: StringName
## As the export menu shows it ("Koala Painter").
var name: String
## Without the dot ("koa").
var extension: String
## The modes it writes; empty for every mode of the profile.
var modes: Array[StringName] = []
## Whether it stores colour cycling: the export then gives it the cycle ranges
## (AttributePicture.ranges).
var keeps_cycling: bool = false


func _init(exporter_id: StringName, exporter_name: String, file_extension: String,
		for_modes: Array[StringName] = []) -> void:
	id = exporter_id
	name = exporter_name
	extension = file_extension
	modes = for_modes


func writes_mode(mode_id: StringName) -> bool:
	return modes.is_empty() or modes.has(mode_id)


## The file dialog filter ("*.scr ; ZX Spectrum screen").
func filter() -> String:
	return "*.%s ; %s" % [extension, name]


## Why `shown` cannot be written in this format, for the user; empty when it can.
func problems(_shown: AttributePicture, _mode: TargetMode) -> PackedStringArray:
	return PackedStringArray()


## What the file will not keep, for the user (Deluxe Paint has no Smooth
## cycling); the export goes ahead.
func warnings(_shown: AttributePicture, _mode: TargetMode) -> PackedStringArray:
	return PackedStringArray()


## The file's bytes. Call only when problems() is empty.
func write(_shown: AttributePicture, _mode: TargetMode) -> PackedByteArray:
	return PackedByteArray()


## Files written beside the main one, by extension without the dot: a raw VGA
## dump's palette ("pal"). Each goes to the main file's path with its extension
## changed. Call only when problems() is empty.
func companions(_shown: AttributePicture, _mode: TargetMode) -> Dictionary[String, PackedByteArray]:
	return {}


## Whether this format can be read.
func can_read() -> bool:
	return false


## Whether `bytes`, from a file with this extension (lower case, no dot), look
## like this format.
func recognizes(_bytes: PackedByteArray, _file_extension: String) -> bool:
	return false


## The picture in `bytes`, for a document of `profile`.
func read(_bytes: PackedByteArray) -> TargetImport:
	return TargetImport.failure("%s files cannot be read." % name)
