class_name EmbeddedFont
extends RefCounted
## A user font file kept inside the document (decision D-05), so the document
## opens the same on every computer. The id is a hash of the files, so the same
## font added twice is kept once.
##
## A TrueType or OpenType font is one file. A BMFont is its .fnt file and the
## page pictures it names. An image-grid font is one picture holding the letters
## in cells of `cell` pixels, left to right and top to bottom, from `first_code`.

enum Format { TTF, BMFONT, GRID }

## Characters an image-grid font starts at when not told otherwise (space).
const DEFAULT_FIRST_CODE: int = 32

var id: String = ""
## Shown in the font list: the file name without its extension.
var name: String = ""
var format: Format = Format.TTF
## File name → bytes. The main file is `main_file`.
var files: Dictionary[String, PackedByteArray] = {}
var main_file: String = ""
## For GRID: the size of one letter's cell, and the first character's code.
var cell: Vector2i = Vector2i(8, 8)
var first_code: int = DEFAULT_FIRST_CODE


## Sets the id from the files' contents and the grid settings.
func update_id() -> void:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	var names: Array[String] = files.keys()
	names.sort()
	for file: String in names:
		context.update(file.to_utf8_buffer())
		context.update(files[file])
	context.update(var_to_bytes([format, cell, first_code]))
	id = context.finish().hex_encode().left(16)


func main_bytes() -> PackedByteArray:
	return files.get(main_file, PackedByteArray())
