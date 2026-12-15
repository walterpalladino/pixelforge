class_name ByteWriter
extends RefCounted
## Builds a file's bytes, little- or big-endian.

var bytes: PackedByteArray = PackedByteArray()
var big_endian: bool = false


func _init(big: bool = false) -> void:
	big_endian = big


func u8(value: int) -> ByteWriter:
	bytes.append(value & 0xFF)
	return self


func u16(value: int) -> ByteWriter:
	if big_endian:
		bytes.append(value >> 8 & 0xFF)
		bytes.append(value & 0xFF)
	else:
		bytes.append(value & 0xFF)
		bytes.append(value >> 8 & 0xFF)
	return self


func u32(value: int) -> ByteWriter:
	if big_endian:
		u16(value >> 16 & 0xFFFF)
		u16(value & 0xFFFF)
	else:
		u16(value & 0xFFFF)
		u16(value >> 16 & 0xFFFF)
	return self


func put(data: PackedByteArray) -> ByteWriter:
	bytes.append_array(data)
	return self


## Latin-1 text.
func text(value: String) -> ByteWriter:
	for at: int in value.length():
		bytes.append(value.unicode_at(at) & 0xFF)
	return self


## `count` zero bytes.
func zeros(count: int) -> ByteWriter:
	var filler: PackedByteArray = PackedByteArray()
	filler.resize(count)
	bytes.append_array(filler)
	return self


func size() -> int:
	return bytes.size()
