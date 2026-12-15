class_name ByteReader
extends RefCounted
## Reads numbers from a file's bytes, little- or big-endian. Reading past the end
## gives 0 and sets `short`, so codecs can check once at the end.

var bytes: PackedByteArray
var position: int = 0
var big_endian: bool = false
## Set when a read went past the end.
var short: bool = false


func _init(data: PackedByteArray, big: bool = false) -> void:
	bytes = data
	big_endian = big


func remaining() -> int:
	return maxi(0, bytes.size() - position)


func u8() -> int:
	if position >= bytes.size():
		short = true
		position += 1
		return 0
	position += 1
	return bytes[position - 1]


func u16() -> int:
	var first: int = u8()
	var second: int = u8()
	return (first << 8 | second) if big_endian else (second << 8 | first)


func i16() -> int:
	var value: int = u16()
	return value - 0x10000 if value >= 0x8000 else value


func u32() -> int:
	var first: int = u16()
	var second: int = u16()
	return (first << 16 | second) if big_endian else (second << 16 | first)


func i32() -> int:
	var value: int = u32()
	return value - 0x100000000 if value >= 0x80000000 else value


## The next `count` bytes (fewer at the end, which sets `short`).
func take(count: int) -> PackedByteArray:
	var end: int = position + count
	if end > bytes.size():
		short = true
	var part: PackedByteArray = bytes.slice(position, mini(end, bytes.size()))
	position = end
	return part


func skip(count: int) -> void:
	position += count
	if position > bytes.size():
		short = true


## Latin-1 text of `count` bytes.
func text(count: int) -> String:
	return ByteReader.latin1(take(count))


## NUL bytes come out as "␀", since strings cannot hold them.
static func latin1(data: PackedByteArray) -> String:
	var result: String = ""
	for byte: int in data:
		result += String.chr(byte if byte != 0 else 0x2400)
	return result
