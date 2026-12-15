class_name FontImport
extends RefCounted
## Reads a user's font files into an EmbeddedFont, to be kept in the document
## (decision D-05):
##
## - .ttf, .otf, .ttc, .woff, .woff2: the one file.
## - .fnt (BMFont, text or XML): the file and every page picture it names, from
##   the same folder. Binary .fnt files are refused.
## - .png: an image-grid bitmap font, with the cell size and first character
##   given by the caller.

const OUTLINE_EXTENSIONS: PackedStringArray = ["ttf", "otf", "ttc", "woff", "woff2"]
const FILTERS: PackedStringArray = ["*.ttf, *.otf, *.ttc, *.woff, *.woff2 ; Font files",
	"*.fnt ; BMFont", "*.png ; Image-grid font"]
## Largest font file (or BMFont page) accepted.
const MAX_BYTES: int = 32 * 1024 * 1024


## What read() found: the font, or what went wrong.
class Outcome:
	extends RefCounted
	var font: EmbeddedFont = null
	var error: String = ""


## Whether a path is an image-grid font, which needs a cell size.
static func is_grid(path: String) -> bool:
	return path.get_extension().to_lower() == "png"


static func read(path: String, cell: Vector2i = Vector2i(8, 8),
		first_code: int = EmbeddedFont.DEFAULT_FIRST_CODE) -> Outcome:
	var outcome: Outcome = Outcome.new()
	var extension: String = path.get_extension().to_lower()
	var font: EmbeddedFont = EmbeddedFont.new()
	font.name = path.get_file().get_basename()
	font.main_file = path.get_file()
	var bytes: PackedByteArray = _bytes_of(path)
	if bytes.is_empty():
		outcome.error = "Could not read %s." % path.get_file()
		return outcome
	font.files[font.main_file] = bytes
	if OUTLINE_EXTENSIONS.has(extension):
		font.format = EmbeddedFont.Format.TTF
	elif extension == "fnt":
		font.format = EmbeddedFont.Format.BMFONT
		outcome.error = _add_pages(font, bytes, path.get_base_dir())
	elif extension == "png":
		font.format = EmbeddedFont.Format.GRID
		font.cell = cell.max(Vector2i.ONE)
		font.first_code = clampi(first_code, 0, 0x10FFFF)
		var picture: Image = Image.new()
		if picture.load_png_from_buffer(bytes) != OK:
			outcome.error = "%s is not a PNG picture." % path.get_file()
		elif picture.get_width() < font.cell.x or picture.get_height() < font.cell.y:
			outcome.error = "%s is smaller than one %d×%d cell." % [path.get_file(), font.cell.x, font.cell.y]
	else:
		outcome.error = "%s is not a font PixelForge can read." % path.get_file()
	if outcome.error.is_empty():
		font.update_id()
		outcome.font = font
	return outcome


## The page pictures a text or XML BMFont names (file="..."), read from `folder`.
static func page_files(fnt: PackedByteArray) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	var pages: RegEx = RegEx.create_from_string("page\\s[^\\n]*?file=\"([^\"]+)\"")
	for found: RegExMatch in pages.search_all(fnt.get_string_from_utf8()):
		if not names.has(found.get_string(1)):
			names.append(found.get_string(1))
	return names


static func _add_pages(font: EmbeddedFont, fnt: PackedByteArray, folder: String) -> String:
	if fnt.size() >= 3 and fnt.slice(0, 3).get_string_from_ascii() == "BMF":
		return "Binary BMFont files cannot be read; save the font as text or XML."
	var names: PackedStringArray = page_files(fnt)
	if names.is_empty():
		return "%s names no page pictures." % font.main_file
	for file: String in names:
		# Pages live beside the .fnt; nothing outside that folder is read.
		if file.get_file() != file:
			return "The page %s is not in the font's folder." % file
		var bytes: PackedByteArray = _bytes_of(folder.path_join(file))
		if bytes.is_empty():
			return "The page %s of %s is missing." % [file, font.main_file]
		font.files[file] = bytes
	return ""


static func _bytes_of(path: String) -> PackedByteArray:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return PackedByteArray()
	return file.get_buffer(file.get_length())
