class_name LicensesDialog
extends SectionWindow
## Help > Licences (M6-17, ported from TweenVision): what PixelForge is made with,
## and on what terms. PixelForge's own licence (MIT), Godot's, the pixel font's
## (font8x8, public domain), where the built-in palettes come from, and every
## third-party part of Godot with the texts of their licences. GdUnit4, the test
## framework, is not in the app (the export leaves addons/ out), so not here.

const OWN_LICENSE: String = "res://LICENSE"
const FONT_LICENSE: String = "res://assets/fonts/font8x8-LICENSE.txt"
const PALETTE_SOURCES: String = "res://assets/palettes/README.md"
## Licence texts are wrapped at about 80 columns; a line at least this long is
## taken to go on in the next one, so the text can wrap to the window instead.
const _WRAPPED_LINE: int = 50


func _init() -> void:
	# First: the base makes the list and the page.
	super()
	title = "Licences"
	add_section("PixelForge", "pixelforge", func() -> String: return _own_text())
	add_section("Godot Engine", "godot", func() -> String: return plain(Engine.get_license_text()))
	add_section("Pixel font", "font", func() -> String: return _font_text())
	add_section("Built-in palettes", "palettes", func() -> String: return _palette_text())
	add_section("Parts of Godot", "parts", func() -> String: return _parts_text())
	var licenses: Dictionary = Engine.get_license_info()
	for license_name: String in licenses:
		var text: String = str(licenses[license_name])
		add_section("  " + license_name, "license-" + license_name,
			func() -> String: return "[b]%s[/b]\n\n%s" % [SectionWindow.escaped(license_name), plain(text)])
	show_section(0)


## The names in the Licence texts part of the list, as Godot gives them.
static func license_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for license_name: String in Engine.get_license_info():
		names.append(license_name)
	return names


## Plain text as BBCode, its hard-wrapped paragraphs joined so they wrap to the
## page. Short lines, indented lines and blank lines stay as they are.
static func plain(text: String) -> String:
	var lines: PackedStringArray = text.replace("\r", "").split("\n")
	var joined: PackedStringArray = []
	var going_on: bool = false
	for line: String in lines:
		var starts_flush: bool = not line.is_empty() and line[0] != " " and line[0] != "\t"
		if going_on and starts_flush:
			joined[joined.size() - 1] += " " + line
		else:
			joined.append(line)
		going_on = starts_flush and line.length() >= _WRAPPED_LINE
	return SectionWindow.escaped("\n".join(joined))


static func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _own_text() -> String:
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	return "[b]PixelForge %s[/b]\n\nPixelForge is free software under the MIT licence. It is made with " \
		% version + "the Godot Engine and the parts listed here, each under its own licence.\n\n" \
		+ plain(_read(OWN_LICENSE))


func _font_text() -> String:
	return "PixelForge's pixel font is drawn from font8x8 by Daniel Hepper, from the IBM VGA fonts " \
		+ "via Marcel Sondaar. It is in the public domain.\n\n[code]%s[/code]" \
		% SectionWindow.escaped(_read(FONT_LICENSE).strip_edges())


func _palette_text() -> String:
	var sources: String = _read(PALETTE_SOURCES)
	if sources.is_empty():
		return ""
	# Only the README's table: the rest of it is for developers.
	var rows: PackedStringArray = []
	for line: String in sources.split("\n"):
		if line.begins_with("|"):
			rows.append(line)
	return "The colours of the built-in palettes are facts about old machines; where a palette " \
		+ "was made by a person, it is named after them.\n\n" + ManualText.sections("\n".join(rows), false)[0].bbcode


## Godot's third-party parts: who holds the copyright, and under which licence.
func _parts_text() -> String:
	var parts: PackedStringArray = ["Godot is made with these parts. Their licences are listed below this page."]
	for component: Dictionary in Engine.get_copyright_info():
		var lines: PackedStringArray = ["[b]%s[/b]" % SectionWindow.escaped(str(component.get("name", "")))]
		var pieces: Array = component.get("parts", [])
		for at: int in pieces.size():
			var piece: Dictionary = pieces[at]
			var holders: PackedStringArray = piece.get("copyright", PackedStringArray())
			for holder: String in holders:
				lines.append("(c) " + SectionWindow.escaped(holder))
			lines.append("Licence: " + SectionWindow.escaped(str(piece.get("license", ""))))
		parts.append("\n".join(lines))
	return "\n\n".join(parts)
