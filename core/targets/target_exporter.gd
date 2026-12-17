class_name TargetExporter
extends RefCounted
## A file format of the machine itself, such as the ZX Spectrum's .scr or C64
## Koala: each profile extends this for its formats. It gets the picture as
## exported (IndexedPicture: stacked indices and the palette) and returns the
## file's bytes.

var id: StringName
## As the export menu shows it ("Koala Painter").
var name: String
## Without the dot ("koa").
var extension: String
## The modes it writes; empty for every mode of the profile.
var modes: Array[StringName] = []


func _init(exporter_id: StringName, exporter_name: String, file_extension: String,
		for_modes: Array[StringName] = []) -> void:
	id = exporter_id
	name = exporter_name
	extension = file_extension
	modes = for_modes


func writes_mode(mode_id: StringName) -> bool:
	return modes.is_empty() or modes.has(mode_id)


## Why `picture` cannot be written in this format, for the user; empty when it can.
func problems(_picture: IndexedPicture, _mode: TargetMode) -> PackedStringArray:
	return PackedStringArray()


## The file's bytes. Call only when problems() is empty.
func write(_picture: IndexedPicture, _mode: TargetMode) -> PackedByteArray:
	return PackedByteArray()
