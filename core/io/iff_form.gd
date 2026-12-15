class_name IffForm
extends RefCounted
## Splits an IFF file ("FORM") into its chunks, and builds one. Numbers in these
## files are big-endian; chunks start on even positions. Ported from TweenVision.

class Chunk:
	extends RefCounted
	var id: String
	var data: PackedByteArray

	func size() -> int:
		return data.size()

	func reader() -> ByteReader:
		return ByteReader.new(data, true)


const HEADER_SIZE: int = 8
const FORM_HEADER_SIZE: int = 12

## What the file holds, such as "ILBM" or "PBM ".
var type: String = ""
var chunks: Array[Chunk] = []
## Empty when all is well.
var error: String = ""


static func parse(bytes: PackedByteArray) -> IffForm:
	var form: IffForm = IffForm.new()
	if bytes.size() < FORM_HEADER_SIZE or ByteReader.latin1(bytes.slice(0, 4)) != "FORM":
		form.error = "Not an IFF file."
		return form
	var reader: ByteReader = ByteReader.new(bytes, true)
	reader.skip(4)
	# Some writers get the FORM length wrong; the file's end is as good.
	var end: int = mini(HEADER_SIZE + reader.u32(), bytes.size())
	form.type = reader.text(4)
	while reader.position + HEADER_SIZE <= end:
		var chunk: Chunk = Chunk.new()
		chunk.id = reader.text(4)
		var length: int = reader.u32()
		if reader.position + length > end:
			form.error = "The file is damaged: its %s part is cut short." % chunk.id
			return form
		chunk.data = reader.take(length)
		form.chunks.append(chunk)
		reader.skip(length & 1)
	return form


## The first chunk with this id, or null.
func find(id: String) -> Chunk:
	for chunk: Chunk in chunks:
		if chunk.id == id:
			return chunk
	return null


## Every chunk with this id, in order.
func find_all(id: String) -> Array[Chunk]:
	var found: Array[Chunk] = []
	for chunk: Chunk in chunks:
		if chunk.id == id:
			found.append(chunk)
	return found


## Appends a chunk (id, length, data, pad byte) to `to`.
static func add_chunk(to: ByteWriter, id: String, data: PackedByteArray) -> void:
	to.text(id)
	to.u32(data.size())
	to.put(data)
	if data.size() & 1:
		to.u8(0)


## A whole "FORM" of `form_type` around the chunks in `body`.
static func form(form_type: String, body: PackedByteArray) -> PackedByteArray:
	var inner: ByteWriter = ByteWriter.new(true)
	inner.text(form_type).put(body)
	var file: ByteWriter = ByteWriter.new(true)
	add_chunk(file, "FORM", inner.bytes)
	return file.bytes
