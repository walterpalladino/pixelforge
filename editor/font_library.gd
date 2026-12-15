class_name FontLibrary
extends RefCounted
## Finds the font a TextStyle names (decision D-05): the built-in pixel font and
## Sans by id, the computer's fonts by family name, and fonts embedded in the
## document by id. Every font gets antialiasing, hinting and subpixel positioning
## turned off; letters a font lacks come from Sans.
##
## Loaded files and sized fonts are kept for reuse, so typing does not load a
## font again for every letter.


## One entry of the font list.
class Choice:
	extends RefCounted
	var source: TextStyle.Source
	var font_id: String
	var label: String

	static func of(from: TextStyle.Source, id: String, shown: String) -> Choice:
		var choice: Choice = Choice.new()
		choice.source = from
		choice.font_id = id
		choice.label = shown
		return choice


const PIXEL_FILE: String = "res://assets/fonts/pixelforge8.png"
## BMFont files are written here to be loaded: Godot reads them only from files.
const CACHE_FOLDER: String = "user://font_cache"

static var _files: Dictionary[String, FontFile] = {}
static var _grids: Dictionary[String, Image] = {}
static var _sized: Dictionary[String, TextFont] = {}
static var _system_names: PackedStringArray = PackedStringArray()


## The font list: the built-in fonts, the document's embedded fonts, then the
## computer's fonts by name.
static func choices(document: Document) -> Array[Choice]:
	var found: Array[Choice] = [
		Choice.of(TextStyle.Source.BUILTIN, TextStyle.PIXEL, "Pixel (built-in)"),
		Choice.of(TextStyle.Source.BUILTIN, TextStyle.SANS, "Sans (built-in)"),
	]
	if document != null:
		for font: EmbeddedFont in document.get_fonts():
			found.append(Choice.of(TextStyle.Source.EMBEDDED, font.id, "%s (in document)" % font.name))
	for family: String in system_fonts():
		found.append(Choice.of(TextStyle.Source.SYSTEM, family, family))
	return found


## The computer's font families, sorted; hidden ones left out.
static func system_fonts() -> PackedStringArray:
	if _system_names.is_empty():
		var names: Array[String] = []
		for family: String in OS.get_system_fonts():
			if not family.begins_with("."):
				names.append(family)
		names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
		_system_names = PackedStringArray(names)
	return _system_names


## The font for a style, or null when it cannot be found on this computer or in
## the document.
static func font_for(style: TextStyle, document: Document) -> TextFont:
	var key: String = _key(style.source, style.font_id)
	var sized_key: String = "%s@%d" % [key, style.size]
	if _sized.has(sized_key):
		return _sized[sized_key]
	var font: TextFont = null
	var embedded: EmbeddedFont = document.get_font(style.font_id) if document != null else null
	if style.source == TextStyle.Source.EMBEDDED and embedded != null \
			and embedded.format == EmbeddedFont.Format.GRID:
		var picture: Image = _grid_picture(embedded)
		if picture != null:
			font = TextFont.from_grid(picture, embedded.cell, embedded.first_code, style.size)
	else:
		var file: FontFile = _file_for(style.source, style.font_id, embedded)
		if file != null:
			font = TextFont.from_file(file, style.size)
	if font == null:
		return null
	if not (style.source == TextStyle.Source.BUILTIN and style.font_id == TextStyle.SANS):
		var sans: TextStyle = TextStyle.new()
		sans.font_id = TextStyle.SANS
		sans.size = style.size
		font.fallback = font_for(sans, null)
	_sized[sized_key] = font
	return font


static func is_available(style: TextStyle, document: Document) -> bool:
	return font_for(style, document) != null


## What the font is called in the list, or its id when it cannot be found.
static func label_of(style: TextStyle, document: Document) -> String:
	for choice: Choice in [Choice.of(TextStyle.Source.BUILTIN, TextStyle.PIXEL, "Pixel"),
			Choice.of(TextStyle.Source.BUILTIN, TextStyle.SANS, "Sans")]:
		if choice.source == style.source and choice.font_id == style.font_id:
			return choice.label
	if style.source == TextStyle.Source.EMBEDDED and document != null and document.get_font(style.font_id) != null:
		return document.get_font(style.font_id).name
	return style.font_id


static func _key(source: TextStyle.Source, font_id: String) -> String:
	return "%d/%s" % [source, font_id]


static func _file_for(source: TextStyle.Source, font_id: String, embedded: EmbeddedFont) -> FontFile:
	var key: String = _key(source, font_id)
	if _files.has(key):
		return _files[key]
	var file: FontFile = null
	match source:
		TextStyle.Source.BUILTIN:
			if font_id == TextStyle.PIXEL:
				file = load(PIXEL_FILE) as FontFile
			elif font_id == TextStyle.SANS:
				file = FontFile.new()
				# Open Sans, which is part of Godot.
				file.data = (ThemeDB.fallback_font as FontFile).data
		TextStyle.Source.SYSTEM:
			var path: String = OS.get_system_font_path(font_id) if system_fonts().has(font_id) else ""
			if not path.is_empty():
				file = FontFile.new()
				file.load_dynamic_font(path)
		TextStyle.Source.EMBEDDED:
			if embedded != null:
				file = _embedded_file(embedded)
	# Some files load but cannot be drawn.
	if file == null or (file.data.is_empty() and file.fixed_size <= 0) or file.get_ascent(8) <= 0.0:
		return null
	# The pixel font is a shared imported resource and a bitmap already.
	if file.fixed_size <= 0:
		TextFont.prepare(file)
	_files[key] = file
	return file


static func _embedded_file(embedded: EmbeddedFont) -> FontFile:
	var file: FontFile = FontFile.new()
	if embedded.format == EmbeddedFont.Format.TTF:
		file.data = embedded.main_bytes()
		return file
	var folder: String = CACHE_FOLDER.path_join(embedded.id)
	DirAccess.make_dir_recursive_absolute(folder)
	for name: String in embedded.files:
		var out: FileAccess = FileAccess.open(folder.path_join(name), FileAccess.WRITE)
		if out == null:
			return null
		out.store_buffer(embedded.files[name])
		out.close()
	return file if file.load_bitmap_font(folder.path_join(embedded.main_file)) == OK else null


static func _grid_picture(embedded: EmbeddedFont) -> Image:
	if not _grids.has(embedded.id):
		var picture: Image = Image.new()
		if picture.load_png_from_buffer(embedded.main_bytes()) != OK:
			return null
		_grids[embedded.id] = picture
	return _grids[embedded.id]
