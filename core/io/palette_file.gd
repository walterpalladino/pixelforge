class_name PaletteFile
extends RefCounted
## Palette files from other programs, chosen by file extension:
##
## - `.pal`: JASC (Paint Shop Pro) text palettes. Microsoft RIFF palettes, which
##   use the same extension, are read too.
## - `.gpl`: GIMP palettes, with their name.
## - `.hex`: Lospec, one `rrggbb` per line (see HexPalette).
## - `.act`: Adobe colour tables, 256 RGB triples and maybe a count.
##
## Colours are read as opaque 8-bit RGB. Files with fewer than 2 or more than 256
## colours are refused.

const EXTENSIONS: PackedStringArray = ["pal", "gpl", "hex", "act"]
## For file dialogs.
const FILTERS: PackedStringArray = [
	"*.pal ; JASC palette",
	"*.gpl ; GIMP palette",
	"*.hex ; Lospec palette",
	"*.act ; Adobe colour table",
]
const ACT_SIZE: int = 768
const NO_TRANSPARENCY: int = 0xFFFF


## What a palette file holds.
class Contents:
	extends RefCounted
	var colors: PackedColorArray = PackedColorArray()
	## From the file when it names the palette (GIMP), otherwise the file's name.
	var name: String = ""
	## What went wrong; empty when the file was read.
	var error: String = ""


## Reads any supported palette file.
static func read(path: String) -> Contents:
	var contents: Contents = Contents.new()
	var extension: String = path.get_extension().to_lower()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if not EXTENSIONS.has(extension):
		contents.error = "\"%s\" is not a palette file (.pal, .gpl, .hex or .act)." % path.get_file()
		return contents
	if bytes.is_empty():
		contents.error = "\"%s\" could not be read." % path.get_file()
		return contents
	contents.name = path.get_file().get_basename()
	match extension:
		"pal":
			contents.colors = parse_riff(bytes) if is_riff(bytes) else parse_jasc(bytes.get_string_from_utf8())
		"gpl":
			var text: String = bytes.get_string_from_utf8()
			contents.colors = parse_gimp(text)
			var gimp_name: String = gimp_name_of(text)
			if not gimp_name.is_empty():
				contents.name = gimp_name
		"hex":
			contents.colors = HexPalette.parse(bytes.get_string_from_utf8())
		"act":
			contents.colors = parse_act(bytes)
	if contents.colors.is_empty():
		contents.error = "\"%s\" is not a palette this program can read." % path.get_file()
	elif contents.colors.size() < Palette.MIN_SIZE or contents.colors.size() > Palette.MAX_SIZE:
		contents.error = "\"%s\" has %d colours; a palette has 2 to 256." % [path.get_file(), contents.colors.size()]
		contents.colors = PackedColorArray()
	return contents


## Writes the palette in the format of the path's extension. Returns what went
## wrong, or an empty string.
static func write(palette: Palette, path: String) -> String:
	var colors: PackedColorArray = palette.get_colors()
	var bytes: PackedByteArray
	match path.get_extension().to_lower():
		"pal":
			bytes = format_jasc(colors).to_utf8_buffer()
		"gpl":
			bytes = format_gimp(colors, palette.name).to_utf8_buffer()
		"hex":
			bytes = HexPalette.format(colors).to_utf8_buffer()
		"act":
			bytes = format_act(colors)
		_:
			return "Palettes are saved as .pal, .gpl, .hex or .act."
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_buffer(bytes):
		return "Could not save %s." % path.get_file()
	return ""


# JASC: "JASC-PAL", "0100", the count, then "R G B" per line, CRLF line ends.

static func parse_jasc(text: String) -> PackedColorArray:
	var lines: PackedStringArray = _lines(text)
	if lines.size() < 3 or lines[0] != "JASC-PAL" or not lines[2].is_valid_int():
		return PackedColorArray()
	var count: int = lines[2].to_int()
	if count < 1 or lines.size() < 3 + count:
		return PackedColorArray()
	var colors: PackedColorArray = PackedColorArray()
	for at: int in count:
		var color: Color = _rgb_of(lines[3 + at].split(" ", false))
		if color.a == 0.0:
			return PackedColorArray()
		colors.append(color)
	return colors


static func format_jasc(colors: PackedColorArray) -> String:
	var text: String = "JASC-PAL\r\n0100\r\n%d\r\n" % colors.size()
	for color: Color in colors:
		text += "%d %d %d\r\n" % [color.r8, color.g8, color.b8]
	return text


# RIFF: "RIFF" size "PAL " then a "data" chunk: version, count (little-endian
# 16-bit), then R G B flags per entry.

static func is_riff(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" \
		and bytes.slice(8, 12).get_string_from_ascii() == "PAL "


static func parse_riff(bytes: PackedByteArray) -> PackedColorArray:
	var at: int = 12
	while at + 8 <= bytes.size():
		var chunk: String = bytes.slice(at, at + 4).get_string_from_ascii()
		var length: int = bytes.decode_u32(at + 4)
		if chunk == "data" and length >= 4 and at + 8 + length <= bytes.size():
			var count: int = bytes.decode_u16(at + 10)
			if length < 4 + count * 4:
				return PackedColorArray()
			var colors: PackedColorArray = PackedColorArray()
			for entry: int in count:
				var offset: int = at + 12 + entry * 4
				colors.append(Color8(bytes[offset], bytes[offset + 1], bytes[offset + 2]))
			return colors
		at += 8 + length + (length & 1)
	return PackedColorArray()


# GIMP: "GIMP Palette", optional "Name:" and "Columns:" lines, "#" comments, then
# "R G B name" per line.

static func parse_gimp(text: String) -> PackedColorArray:
	var lines: PackedStringArray = _lines(text)
	if lines.is_empty() or lines[0] != "GIMP Palette":
		return PackedColorArray()
	var colors: PackedColorArray = PackedColorArray()
	for at: int in range(1, lines.size()):
		var line: String = lines[at]
		if line.begins_with("#") or line.begins_with("Name:") or line.begins_with("Columns:"):
			continue
		var color: Color = _rgb_of(line.replace("\t", " ").split(" ", false))
		if color.a == 0.0:
			return PackedColorArray()
		colors.append(color)
	return colors


## The name a GIMP palette gives itself, or an empty string.
static func gimp_name_of(text: String) -> String:
	for line: String in _lines(text):
		if line.begins_with("Name:"):
			return line.trim_prefix("Name:").strip_edges()
	return ""


static func format_gimp(colors: PackedColorArray, palette_name: String) -> String:
	var text: String = "GIMP Palette\nName: %s\nColumns: 16\n#\n" % palette_name.replace("\n", " ")
	for color: Color in colors:
		text += "%3d %3d %3d\t%s\n" % [color.r8, color.g8, color.b8, color.to_html(false)]
	return text


# ACT: 256 RGB triples. An optional 4-byte tail holds the count and the
# transparent index (big-endian 16-bit; 0xFFFF for none).

static func parse_act(bytes: PackedByteArray) -> PackedColorArray:
	if bytes.size() != ACT_SIZE and bytes.size() != ACT_SIZE + 4:
		return PackedColorArray()
	var count: int = 256
	if bytes.size() == ACT_SIZE + 4:
		count = (bytes[ACT_SIZE] << 8) | bytes[ACT_SIZE + 1]
		if count == 0 or count > 256:
			count = 256
	var colors: PackedColorArray = PackedColorArray()
	for at: int in count:
		colors.append(Color8(bytes[at * 3], bytes[at * 3 + 1], bytes[at * 3 + 2]))
	return colors


## Always written with the tail, so the count survives; unused entries are black.
static func format_act(colors: PackedColorArray) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(ACT_SIZE + 4)
	for at: int in mini(colors.size(), 256):
		bytes[at * 3] = colors[at].r8
		bytes[at * 3 + 1] = colors[at].g8
		bytes[at * 3 + 2] = colors[at].b8
	var count: int = mini(colors.size(), 256)
	bytes[ACT_SIZE] = count >> 8
	bytes[ACT_SIZE + 1] = count & 0xFF
	bytes[ACT_SIZE + 2] = NO_TRANSPARENCY >> 8
	bytes[ACT_SIZE + 3] = NO_TRANSPARENCY & 0xFF
	return bytes


## Lines without line ends or outer spaces; blank lines are left out.
static func _lines(text: String) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if not line.is_empty():
			lines.append(line)
	return lines


## The colour from the first three fields (0–255 each); transparent when they are
## not three such numbers.
static func _rgb_of(fields: PackedStringArray) -> Color:
	if fields.size() < 3:
		return Color.TRANSPARENT
	var channels: PackedInt32Array = PackedInt32Array()
	for at: int in 3:
		if not fields[at].is_valid_int():
			return Color.TRANSPARENT
		var value: int = fields[at].to_int()
		if value < 0 or value > 255:
			return Color.TRANSPARENT
		channels.append(value)
	return Color8(channels[0], channels[1], channels[2])
