class_name DocumentFile
extends RefCounted
## Saves and loads .pforge files: a ZIP holding
##
## - document.json: size, palettes, palette blend, indices, cycle ranges and
##   layer properties;
## - layers/NNN.rg8: each layer's raw RG8 bytes (index, coverage), row by row,
##   numbered bottom first (the ZIP compresses them);
## - references/NNN.png: the truecolour picture of each Reference layer;
## - fonts/<id>/<file>: the files of each embedded font (D-05). Text layers keep
##   their text in document.json and their last drawn pixels like any layer, so
##   they look right even when no font can be loaded;
## - thumbnail.png: a small picture to recognise the file by.
##
## docs/FILE_FORMAT.md describes every field; MigrationChain upgrades older formats.

const EXTENSION: String = "pforge"
const DOCUMENT_ENTRY: String = "document.json"
const THUMBNAIL_ENTRY: String = "thumbnail.png"
const LAYER_FOLDER: String = "layers/"
const REFERENCE_FOLDER: String = "references/"
const FONT_FOLDER: String = "fonts/"
const APP: String = "PixelForge"
const NOT_A_DOCUMENT: String = "Not a PixelForge document."
const MAX_FONTS: int = 256
## Font ids are hex hashes (see EmbeddedFont.update_id()).
const FONT_ID_PATTERN: String = "^[0-9a-f]{1,64}$"


## Returns what went wrong, or an empty string. An existing file is replaced only
## once the new one is complete and reads back.
static func write(document: Document, path: String, thumbnail: Image = null) -> String:
	var unfinished: String = path + ".saving"
	var zip: ZIPPacker = ZIPPacker.new()
	var error: Error = zip.open(unfinished)
	if error == OK:
		error = _add(zip, DOCUMENT_ENTRY, JsonWriter.write(to_json(document)).to_utf8_buffer())
		for at: int in document.layer_count():
			var layer: Layer = document.get_layer(at)
			if error == OK:
				error = _add(zip, _layer_entry(at), layer.get_image().get_data())
			if error == OK and layer.reference_image != null:
				error = _add(zip, _reference_entry(at), layer.reference_image.save_png_to_buffer())
		for font: EmbeddedFont in document.get_fonts():
			for file: String in font.files:
				if error == OK:
					error = _add(zip, _font_entry(font, file), font.files[file])
		if error == OK and thumbnail != null:
			error = _add(zip, THUMBNAIL_ENTRY, thumbnail.save_png_to_buffer())
		var closed: Error = zip.close()
		error = closed if error == OK else error
	if error == OK and not read(unfinished).is_ok():
		error = ERR_FILE_CORRUPT
	if error == OK:
		error = DirAccess.rename_absolute(unfinished, path)
	if error != OK:
		if FileAccess.file_exists(unfinished):
			DirAccess.remove_absolute(unfinished)
		return "Could not save %s: %s." % [path.get_file(), error_string(error)]
	return ""


static func read(path: String) -> LoadResult:
	if not FileAccess.file_exists(path):
		return LoadResult.failure("Could not open %s: the file does not exist." % path.get_file())
	var zip: ZIPReader = ZIPReader.new()
	if zip.open(path) != OK:
		return LoadResult.failure(NOT_A_DOCUMENT)
	if not zip.file_exists(DOCUMENT_ENTRY):
		zip.close()
		return LoadResult.failure(NOT_A_DOCUMENT)
	var result: LoadResult = _from_json(zip.read_file(DOCUMENT_ENTRY).get_string_from_utf8(), zip)
	zip.close()
	if result.is_ok():
		result.document.mark_saved(path)
	return result


## The file's small picture, or null.
static func read_thumbnail(path: String) -> Image:
	var zip: ZIPReader = ZIPReader.new()
	if zip.open(path) != OK:
		return null
	var bytes: PackedByteArray = PackedByteArray()
	if zip.file_exists(THUMBNAIL_ENTRY):
		bytes = zip.read_file(THUMBNAIL_ENTRY)
	zip.close()
	var picture: Image = Image.new()
	return picture if not bytes.is_empty() and picture.load_png_from_buffer(bytes) == OK else null


## The contents of document.json.
static func to_json(document: Document) -> Dictionary:
	var palettes: Array[Dictionary] = []
	for at: int in document.palette_count():
		palettes.append(_palette_to_json(document.get_palette_at(at)))
	var layers: Array[Dictionary] = []
	for at: int in document.layer_count():
		layers.append(_layer_to_json(document.get_layer(at), at))
	var fonts: Array[Dictionary] = []
	for font: EmbeddedFont in document.get_fonts():
		fonts.append(_font_to_json(font))
	var cells: TargetCells = document.target_cells
	return {
		"format_version": MigrationChain.LATEST,
		"app": APP,
		"width": document.size.x,
		"height": document.size.y,
		"pixel_aspect": document.pixel_aspect,
		"preset": String(document.preset_id),
		"target": {
			"profile": String(document.target_profile),
			"mode": String(document.target_mode),
			"screen": String(document.target_screen),
			"cell_width": cells.cell.x if cells != null else 0,
			"cell_height": cells.cell.y if cells != null else 0,
			"flags": cells.flags.hex_encode() if cells != null else "",
			"colors": cells.colors.hex_encode() if cells != null else "",
		},
		"background_index": document.background_index,
		"primary_index": document.primary_index,
		"secondary_index": document.secondary_index,
		"active_palette": document.active_palette,
		"palettes": palettes,
		"palette_blend": _blend_to_json(document),
		"cycle_ranges": _ranges_to_json(document.cycle_ranges),
		"layers": layers,
		"fonts": fonts,
	}


# Writing ----------------------------------------------------------------------

static func _palette_to_json(palette: Palette) -> Dictionary:
	var colors: Array[String] = []
	for index: int in palette.size():
		colors.append("#" + palette.get_color(index).to_html(false))
	return {
		"name": palette.name,
		"locked": palette.locked,
		"bit_depth": palette.bit_depth,
		"colors": colors,
	}


## Stops name their palette by its place in "palettes".
static func _blend_to_json(document: Document) -> Dictionary:
	var stops: Array[Dictionary] = []
	for stop: PaletteBlend.Stop in document.palette_blend.get_stops():
		stops.append({
			"palette": document.index_of_palette(stop.palette),
			"hold": stop.hold,
			"fade": stop.fade,
		})
	return {"enabled": document.palette_blend.enabled, "stops": stops}


static func _ranges_to_json(ranges: CycleRangeSet) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for cycle: CycleRange in ranges.get_ranges():
		list.append({
			"start": cycle.start_index,
			"end": cycle.end_index,
			"speed": cycle.speed,
			"direction": CycleRange.Direction.keys()[cycle.direction],
			"mode": CycleRange.Mode.keys()[cycle.mode],
			"active": cycle.active,
		})
	return list


static func _layer_to_json(layer: Layer, at: int) -> Dictionary:
	var data: Dictionary = {
		"name": layer.name,
		"kind": Layer.Kind.keys()[layer.kind],
		"visible": layer.visible,
		"locked": layer.locked,
		"alpha_lock": layer.alpha_lock,
		"use_document_ranges": layer.use_document_ranges,
		"cycling_enabled": layer.cycling_enabled,
		"pixels": _layer_entry(at),
		"cycle_ranges": _ranges_to_json(layer.cycle_ranges),
	}
	if layer.kind == Layer.Kind.REFERENCE:
		data["reference_opacity"] = layer.reference_opacity
		if layer.reference_image != null:
			data["reference"] = _reference_entry(at)
	if layer.kind == Layer.Kind.TEXT and layer.text_style != null:
		data["text"] = _style_to_json(layer.text_style)
	return data


static func _style_to_json(style: TextStyle) -> Dictionary:
	return {
		"string": style.text,
		"source": TextStyle.Source.keys()[style.source],
		"font": style.font_id,
		"size": style.size,
		"letter_spacing": style.letter_spacing,
		"line_spacing": style.line_spacing,
		"outline": style.outline,
		"x": style.position.x,
		"y": style.position.y,
		"index": style.index,
		"outline_index": style.outline_index,
	}


static func _font_to_json(font: EmbeddedFont) -> Dictionary:
	var files: Array[String] = []
	files.assign(font.files.keys())
	return {
		"id": font.id,
		"name": font.name,
		"format": EmbeddedFont.Format.keys()[font.format],
		"main": font.main_file,
		"files": files,
		"cell_width": font.cell.x,
		"cell_height": font.cell.y,
		"first_code": font.first_code,
	}


static func _font_entry(font: EmbeddedFont, file: String) -> String:
	return "%s%s/%s" % [FONT_FOLDER, font.id, file]


static func _layer_entry(at: int) -> String:
	return "%s%03d.rg8" % [LAYER_FOLDER, at]


static func _reference_entry(at: int) -> String:
	return "%s%03d.png" % [REFERENCE_FOLDER, at]


static func _add(zip: ZIPPacker, entry: String, bytes: PackedByteArray) -> Error:
	var error: Error = zip.start_file(entry)
	if error == OK:
		error = zip.write_file(bytes)
	if error == OK:
		error = zip.close_file()
	return error


# Reading ----------------------------------------------------------------------

static func _from_json(text: String, zip: ZIPReader) -> LoadResult:
	var reader: JsonReader = JsonReader.parse(text)
	if reader.has_errors():
		return LoadResult.failure("%s %s." % [NOT_A_DOCUMENT, reader.first_error()])
	var version: int = reader.get_int("format_version", 1, 1000000)
	if reader.has_errors():
		return LoadResult.failure("%s %s." % [NOT_A_DOCUMENT, reader.first_error()])
	if version > MigrationChain.LATEST:
		return LoadResult.failure("This document was saved by a newer version of PixelForge.")
	MigrationChain.upgrade(reader.raw(), version)

	var size: Vector2i = Vector2i(
		reader.get_int("width", Document.MIN_SIDE, Document.MAX_SIDE),
		reader.get_int("height", Document.MIN_SIDE, Document.MAX_SIDE))
	var palettes: Array[Palette] = []
	for item: JsonReader in reader.children("palettes", Document.MAX_PALETTES):
		palettes.append(_read_palette(item))
	if palettes.is_empty() and not reader.has_errors():
		reader.fail("palettes", "must hold at least one palette")
	if reader.has_errors():
		return _damaged(reader)

	var document: Document = Document.new(size, palettes[0])
	for at: int in range(1, palettes.size()):
		document.add_palette(palettes[at])
	document.active_palette = reader.get_int("active_palette", 0, palettes.size() - 1)
	document.pixel_aspect = reader.get_float("pixel_aspect", Document.MIN_PIXEL_ASPECT, Document.MAX_PIXEL_ASPECT)
	document.preset_id = StringName(reader.get_string("preset"))
	var target: JsonReader = reader.child("target")
	document.set_target(StringName(target.get_string("profile")), StringName(target.get_string("mode")),
		StringName(target.get_string("screen")))
	document.background_index = reader.get_int("background_index", 0, 255)
	document.primary_index = reader.get_int("primary_index", 0, 255)
	document.secondary_index = reader.get_int("secondary_index", 0, 255)
	_read_ranges(reader, document.cycle_ranges)
	_read_blend(reader.child("palette_blend"), document)
	var result: LoadResult = LoadResult.success(document)
	_read_target_cells(target, document, result)
	for item: JsonReader in reader.children("fonts", MAX_FONTS):
		_read_font(item, zip, result)
	var layers: Array[JsonReader] = reader.children("layers", Document.MAX_LAYERS)
	for at: int in layers.size():
		_read_layer(layers[at], at, zip, result)
	if reader.has_errors():
		return _damaged(reader)
	return result


## What the target keeps per cell (flags such as FLASH, colours such as ink and
## paper). Cells that do not fit the picture are left out with a warning rather
## than failing the whole document.
static func _read_target_cells(reader: JsonReader, document: Document, result: LoadResult) -> void:
	var cell: Vector2i = Vector2i(reader.get_int("cell_width", 0, Document.MAX_SIDE),
		reader.get_int("cell_height", 0, Document.MAX_SIDE))
	var flags_text: String = reader.get_string("flags")
	var colors_text: String = reader.get_string("colors")
	if reader.has_errors() or flags_text.is_empty() and colors_text.is_empty():
		return
	var cells: TargetCells = null
	if _is_hex(flags_text) and (colors_text.is_empty() or _is_hex(colors_text)):
		cells = TargetCells.of(document.size, cell, flags_text.hex_decode(), colors_text.hex_decode())
	if cells == null or not document.set_target_cells(cells):
		result.warnings.append("The attributes kept per cell (ink, paper, FLASH) are damaged and were left out.")


static func _is_hex(text: String) -> bool:
	if text.length() % 2 != 0:
		return false
	for at: int in text.length():
		if "0123456789abcdefABCDEF".find(text[at]) < 0:
			return false
	return true


static func _read_palette(reader: JsonReader) -> Palette:
	var colors: PackedColorArray = PackedColorArray()
	var texts: PackedStringArray = reader.get_strings("colors", Palette.MAX_SIZE)
	for text: String in texts:
		if text.length() != 7 or not text.begins_with("#") or not Color.html_is_valid(text):
			reader.fail("colors", "\"%s\" is not a #rrggbb colour" % text)
			break
		colors.append(Color.html(text))
	if colors.size() < Palette.MIN_SIZE and not reader.has_errors():
		reader.fail("colors", "must hold at least %d colours" % Palette.MIN_SIZE)
	var palette: Palette = Palette.new(colors, reader.get_string("name"))
	var bits: int = reader.get_int("bit_depth", 1, 8)
	if Palette.BIT_DEPTHS.has(bits):
		palette.bit_depth = bits
	elif not reader.has_errors():
		reader.fail("bit_depth", "must be one of %s" % [Palette.BIT_DEPTHS])
	palette.locked = reader.get_bool("locked")
	return palette


static func _read_blend(reader: JsonReader, document: Document) -> void:
	var blend: PaletteBlend = document.palette_blend
	for item: JsonReader in reader.children("stops", PaletteBlend.MAX_STOPS):
		var palette: Palette = document.get_palette_at(item.get_int("palette", 0, document.palette_count() - 1))
		blend.add_stop(PaletteBlend.Stop.new(palette, item.get_float("hold", 0.0, PaletteBlend.MAX_SECONDS),
			item.get_float("fade", 0.0, PaletteBlend.MAX_SECONDS)))
	blend.enabled = reader.get_bool("enabled")


static func _read_ranges(reader: JsonReader, into: CycleRangeSet) -> void:
	for item: JsonReader in reader.children("cycle_ranges", CycleRangeSet.MAX_RANGES):
		var start: int = item.get_int("start", 0, CycleRange.MAX_INDEX)
		var cycle: CycleRange = CycleRange.create(start, item.get_int("end", start, CycleRange.MAX_INDEX),
			item.get_float("speed", CycleRange.MIN_SPEED, CycleRange.MAX_SPEED),
			item.get_enum("direction", CycleRange.Direction) as CycleRange.Direction,
			item.get_enum("mode", CycleRange.Mode) as CycleRange.Mode)
		cycle.active = item.get_bool("active")
		into.add(cycle)


static func _read_layer(reader: JsonReader, at: int, zip: ZIPReader, result: LoadResult) -> void:
	var document: Document = result.document
	var layer: Layer = document.new_layer(reader.get_string("name"),
		reader.get_enum("kind", Layer.Kind) as Layer.Kind)
	layer.visible = reader.get_bool("visible")
	layer.alpha_lock = reader.get_bool("alpha_lock")
	layer.use_document_ranges = reader.get_bool("use_document_ranges")
	layer.cycling_enabled = reader.get_bool("cycling_enabled")
	_read_ranges(reader, layer.cycle_ranges)
	var entry: String = reader.get_string("pixels")
	if not reader.has_errors():
		if not zip.file_exists(entry):
			reader.fail("pixels", "the file %s is missing" % entry)
		else:
			var bytes: PackedByteArray = zip.read_file(entry)
			if bytes.size() != document.size.x * document.size.y * 2:
				reader.fail("pixels", "the file %s has the wrong size" % entry)
			else:
				layer.set_image(Image.create_from_data(document.size.x, document.size.y, false,
					IndexImage.FORMAT, bytes))
	if layer.kind == Layer.Kind.REFERENCE:
		layer.reference_opacity = reader.get_float("reference_opacity", 0.0, 1.0)
		if reader.has("reference"):
			layer.reference_image = _read_reference(zip, reader.get_string("reference"))
			if layer.reference_image == null:
				result.warnings.append("The picture of the reference layer \"%s\" is damaged and was left out."
					% layer.name)
	if layer.kind == Layer.Kind.TEXT:
		if reader.has("text"):
			layer.text_style = _read_style(reader.child("text"))
		else:
			reader.fail("text", "a Text layer needs its text")
	# Locked last: a locked layer refuses edits, including these.
	layer.locked = reader.get_bool("locked")
	document.add_layer(layer)


static func _read_style(reader: JsonReader) -> TextStyle:
	var style: TextStyle = TextStyle.new()
	style.text = reader.get_string("string")
	style.source = reader.get_enum("source", TextStyle.Source) as TextStyle.Source
	style.font_id = reader.get_string("font")
	style.size = reader.get_int("size", TextStyle.MIN_SIZE, TextStyle.MAX_SIZE)
	style.letter_spacing = reader.get_int("letter_spacing", TextStyle.MIN_SPACING, TextStyle.MAX_SPACING)
	style.line_spacing = reader.get_int("line_spacing", TextStyle.MIN_SPACING, TextStyle.MAX_SPACING)
	style.outline = reader.get_bool("outline")
	style.position = Vector2i(reader.get_int("x", -Document.MAX_SIDE * 4, Document.MAX_SIDE * 4),
		reader.get_int("y", -Document.MAX_SIDE * 4, Document.MAX_SIDE * 4))
	style.index = reader.get_int("index", 0, 255)
	style.outline_index = reader.get_int("outline_index", 0, 255)
	return style


## Adds an embedded font. One whose files are missing is left out with a warning:
## its Text layers keep their pixels.
static func _read_font(reader: JsonReader, zip: ZIPReader, result: LoadResult) -> void:
	var font: EmbeddedFont = EmbeddedFont.new()
	font.id = reader.get_string("id")
	font.name = reader.get_string("name")
	font.format = reader.get_enum("format", EmbeddedFont.Format) as EmbeddedFont.Format
	font.main_file = reader.get_string("main")
	font.cell = Vector2i(reader.get_int("cell_width", 1, 1024), reader.get_int("cell_height", 1, 1024))
	font.first_code = reader.get_int("first_code", 0, 0x10FFFF)
	var files: PackedStringArray = reader.get_strings("files", 64)
	if reader.has_errors():
		return
	if RegEx.create_from_string(FONT_ID_PATTERN).search(font.id) == null:
		reader.fail("id", "\"%s\" is not a font id" % font.id)
		return
	for file: String in files:
		var entry: String = _font_entry(font, file)
		if file.get_file() != file or not zip.file_exists(entry):
			result.warnings.append("The font \"%s\" is missing from the file; its text keeps its pixels."
				% font.name)
			return
		font.files[file] = zip.read_file(entry)
	if not font.files.has(font.main_file):
		result.warnings.append("The font \"%s\" is damaged and was left out." % font.name)
		return
	result.document.add_font(font)


static func _read_reference(zip: ZIPReader, entry: String) -> Image:
	if not zip.file_exists(entry):
		return null
	var picture: Image = Image.new()
	return picture if picture.load_png_from_buffer(zip.read_file(entry)) == OK else null


static func _damaged(reader: JsonReader) -> LoadResult:
	return LoadResult.failure("The document is damaged (%s)." % reader.first_error())
