class_name HexPalette
extends RefCounted
## The Lospec `.hex` palette format: one colour per line as `rrggbb`. A leading
## `#` is allowed, and blank lines are skipped.


## The colours in the text, or an empty array when any line is not a colour.
static func parse(text: String) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges().trim_prefix("#")
		if line.is_empty():
			continue
		if line.length() != 6 or not line.is_valid_hex_number():
			return PackedColorArray()
		colors.append(Color.html(line))
	return colors


## The colours as `.hex` text, lower case, one per line.
static func format(colors: PackedColorArray) -> String:
	var text: String = ""
	for color: Color in colors:
		text += color.to_html(false) + "\n"
	return text


## The colours in a `.hex` file, or an empty array when it cannot be read.
static func read(path: String) -> PackedColorArray:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedColorArray()
	return parse(file.get_as_text())
