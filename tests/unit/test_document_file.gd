extends GdUnitTestSuite
## .pforge save and load, and the M0 gate: draw, save, reload, byte-identical.

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("pforge")


func _path(file: String) -> String:
	return _folder.path_join(file)


func _palette_colors(count: int) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in count:
		colors.append(Color8(index, (index * 7) & 255, 255 - index))
	return colors


## A document that uses every saved field.
func _rich_document() -> Document:
	var palette: Palette = Palette.new(_palette_colors(256), "Main")
	palette.bit_depth = 6
	var document: Document = Document.create(Vector2i(40, 30), palette)
	var night: Palette = Palette.grayscale(16, "Night")
	night.locked = true
	document.add_palette(night)
	document.pixel_aspect = 0.83
	document.preset_id = &"vga_13h"
	document.background_index = 3
	document.primary_index = 200
	document.secondary_index = 17
	document.cycle_ranges.add(CycleRange.create(32, 47, 12.5, CycleRange.Direction.PING_PONG, CycleRange.Mode.SMOOTH))
	var bottom: Layer = document.get_layer(0)
	for index: int in 256:
		bottom.set_pixel(index % 40, index / 40, index)
	var top: Layer = document.new_layer("Top")
	top.set_pixel(39, 29, 255)
	top.alpha_lock = true
	top.use_document_ranges = true
	top.cycling_enabled = false
	var own: CycleRange = CycleRange.create(1, 4, 0.5, CycleRange.Direction.REVERSE)
	own.active = false
	top.cycle_ranges.add(own)
	top.visible = false
	top.locked = true
	document.add_layer(top)
	var reference: Layer = document.new_layer("Trace", Layer.Kind.REFERENCE)
	var picture: Image = Image.create_empty(5, 4, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.2, 0.4, 0.6, 1.0))
	reference.reference_image = picture
	reference.reference_opacity = 0.3
	document.add_layer(reference)
	return document


func _assert_same_documents(loaded: Document, original: Document) -> void:
	assert_that(loaded.size).is_equal(original.size)
	assert_float(loaded.pixel_aspect).is_equal_approx(original.pixel_aspect, 0.000001)
	assert_str(loaded.preset_id).is_equal(original.preset_id)
	assert_int(loaded.background_index).is_equal(original.background_index)
	assert_int(loaded.primary_index).is_equal(original.primary_index)
	assert_int(loaded.secondary_index).is_equal(original.secondary_index)
	assert_int(loaded.active_palette).is_equal(original.active_palette)
	assert_int(loaded.palette_count()).is_equal(original.palette_count())
	for at: int in original.palette_count():
		assert_bool(loaded.get_palette_at(at).equals(original.get_palette_at(at))) \
			.override_failure_message("palette %d differs" % at).is_true()
	assert_bool(loaded.cycle_ranges.equals(original.cycle_ranges)).is_true()
	assert_int(loaded.layer_count()).is_equal(original.layer_count())
	for at: int in original.layer_count():
		var a: Layer = loaded.get_layer(at)
		var b: Layer = original.get_layer(at)
		assert_bool(IndexImage.same(a.get_image(), b.get_image())) \
			.override_failure_message("layer %d pixels differ" % at).is_true()
		assert_str(a.name).is_equal(b.name)
		assert_int(a.kind).is_equal(b.kind)
		for property: String in ["visible", "locked", "alpha_lock", "use_document_ranges", "cycling_enabled"]:
			var got: bool = a.get(property)
			var wanted: bool = b.get(property)
			assert_bool(got).override_failure_message("layer %d %s" % [at, property]).is_equal(wanted)
		assert_bool(a.cycle_ranges.equals(b.cycle_ranges)).is_true()


func test_every_field_round_trips() -> void:
	var original: Document = _rich_document()
	assert_str(DocumentFile.write(original, _path("rich.pforge"))).is_empty()
	var result: LoadResult = DocumentFile.read(_path("rich.pforge"))
	assert_bool(result.is_ok()).override_failure_message(result.error).is_true()
	assert_array(result.warnings).is_empty()
	_assert_same_documents(result.document, original)
	var trace: Layer = result.document.get_layer(2)
	assert_float(trace.reference_opacity).is_equal_approx(0.3, 0.0001)
	assert_that(trace.reference_image.get_size()).is_equal(Vector2i(5, 4))
	assert_that(trace.reference_image.get_pixel(2, 2)).is_equal(Color8(51, 102, 153))


func test_m0_gate_draw_save_reload_is_byte_identical() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(320, 200)))
	var document: Document = session.document
	document.primary_index = 7
	document.secondary_index = 12
	session.press(Vector2i(0, 0), Tool.Ink.PRIMARY)
	session.drag(Vector2i(319, 199))
	session.release(Vector2i(100, 199), Tool.Ink.PRIMARY)
	session.press(Vector2i(-5, 100), Tool.Ink.SECONDARY)
	session.release(Vector2i(325, 20), Tool.Ink.SECONDARY)
	var top: Layer = document.new_layer("Top")
	document.add_layer(top)
	session.set_active_layer(top)
	session.press(Vector2i(50, 50), Tool.Ink.PRIMARY)
	session.release(Vector2i(60, 150), Tool.Ink.PRIMARY)
	var expected: Array[PackedByteArray] = []
	for layer: Layer in document.get_layers():
		expected.append(layer.get_image().get_data())

	assert_str(session.save(_path("gate.pforge"))).is_empty()
	assert_bool(document.dirty).is_false()
	var reloaded: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(reloaded.open(_path("gate.pforge"))).is_empty()

	var loaded: Document = reloaded.document
	assert_int(loaded.layer_count()).is_equal(expected.size())
	for at: int in expected.size():
		assert_bool(loaded.get_layer(at).get_image().get_data() == expected[at]) \
			.override_failure_message("layer %d is not byte-identical" % at).is_true()
	assert_bool(loaded.get_palette().equals(document.get_palette())).is_true()
	assert_bool(loaded.dirty).is_false()
	assert_str(loaded.file_path).is_equal(_path("gate.pforge"))


func test_thumbnail_is_stored() -> void:
	var document: Document = _rich_document()
	DocumentFile.write(document, _path("thumb.pforge"), Thumbnail.of(document))
	var thumbnail: Image = DocumentFile.read_thumbnail(_path("thumb.pforge"))
	assert_object(thumbnail).is_not_null()
	assert_that(thumbnail.get_size()).is_equal(Thumbnail.of(document).get_size())


func test_document_json_is_readable_and_versioned() -> void:
	var data: Dictionary = DocumentFile.to_json(_rich_document())
	var version: int = data["format_version"]
	assert_int(version).is_equal(MigrationChain.LATEST)
	var palettes: Array = data["palettes"]
	var first: Dictionary = palettes[0]
	var colors: Array = first["colors"]
	var second: String = colors[1]
	assert_str(second).is_equal("#0107fe")


func test_saving_replaces_an_existing_file() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	DocumentFile.write(document, _path("again.pforge"))
	document.get_layer(0).set_pixel(1, 1, 1)
	assert_str(DocumentFile.write(document, _path("again.pforge"))).is_empty()
	assert_int(DocumentFile.read(_path("again.pforge")).document.get_layer(0).get_index(1, 1)).is_equal(1)
	assert_bool(FileAccess.file_exists(_path("again.pforge.saving"))).is_false()


func test_missing_file() -> void:
	var result: LoadResult = DocumentFile.read(_path("nothing.pforge"))
	assert_bool(result.is_ok()).is_false()
	assert_str(result.error).contains("does not exist")


func test_files_that_are_not_documents() -> void:
	var text: FileAccess = FileAccess.open(_path("text.pforge"), FileAccess.WRITE)
	text.store_string("hello")
	text.close()
	assert_str(DocumentFile.read(_path("text.pforge")).error).is_equal(DocumentFile.NOT_A_DOCUMENT)
	_write_zip(_path("empty.pforge"), {"other.txt": "x"})
	assert_str(DocumentFile.read(_path("empty.pforge")).error).is_equal(DocumentFile.NOT_A_DOCUMENT)


func test_newer_versions_are_refused() -> void:
	var data: Dictionary = DocumentFile.to_json(Document.create(Vector2i(8, 8)))
	data["format_version"] = MigrationChain.LATEST + 1
	_write_zip(_path("newer.pforge"), {DocumentFile.DOCUMENT_ENTRY: JSON.stringify(data)})
	assert_str(DocumentFile.read(_path("newer.pforge")).error).contains("newer version")


func test_damage_is_reported_with_its_place() -> void:
	var data: Dictionary = DocumentFile.to_json(Document.create(Vector2i(8, 8)))
	var palettes: Array = data["palettes"]
	var palette: Dictionary = palettes[0]
	palette["colors"] = ["#000000", "red"]
	_write_zip(_path("bad_colour.pforge"), {DocumentFile.DOCUMENT_ENTRY: JSON.stringify(data)})
	assert_str(DocumentFile.read(_path("bad_colour.pforge")).error).contains("palettes[0].colors")

	data = DocumentFile.to_json(Document.create(Vector2i(8, 8)))
	data["width"] = 5000
	_write_zip(_path("too_wide.pforge"), {DocumentFile.DOCUMENT_ENTRY: JSON.stringify(data)})
	assert_str(DocumentFile.read(_path("too_wide.pforge")).error).contains("width")


func test_missing_or_wrong_sized_layer_pixels() -> void:
	var data: Dictionary = DocumentFile.to_json(Document.create(Vector2i(8, 8)))
	var json: String = JSON.stringify(data)
	_write_zip(_path("no_pixels.pforge"), {DocumentFile.DOCUMENT_ENTRY: json})
	assert_str(DocumentFile.read(_path("no_pixels.pforge")).error).contains("missing")
	_write_zip(_path("short.pforge"), {DocumentFile.DOCUMENT_ENTRY: json, "layers/000.rg8": "abc"})
	assert_str(DocumentFile.read(_path("short.pforge")).error).contains("wrong size")


func test_damaged_reference_pictures_are_left_out_with_a_warning() -> void:
	var document: Document = Document.create(Vector2i(8, 8))
	var reference: Layer = document.new_layer("Trace", Layer.Kind.REFERENCE)
	reference.reference_image = Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	document.add_layer(reference)
	var entries: Dictionary = {
		DocumentFile.DOCUMENT_ENTRY: JSON.stringify(DocumentFile.to_json(document)),
		"layers/000.rg8": document.get_layer(0).get_image().get_data(),
		"layers/001.rg8": reference.get_image().get_data(),
		"references/001.png": "not a png",
	}
	_write_zip(_path("bad_reference.pforge"), entries)
	var result: LoadResult = DocumentFile.read(_path("bad_reference.pforge"))
	assert_bool(result.is_ok()).is_true()
	assert_object(result.document.get_layer(1).reference_image).is_null()
	assert_int(result.warnings.size()).is_equal(1)


## Entries hold text or bytes.
func _write_zip(path: String, entries: Dictionary) -> void:
	var zip: ZIPPacker = ZIPPacker.new()
	zip.open(path)
	for entry: String in entries:
		zip.start_file(entry)
		if entries[entry] is PackedByteArray:
			var bytes: PackedByteArray = entries[entry]
			zip.write_file(bytes)
		else:
			var text: String = entries[entry]
			zip.write_file(text.to_utf8_buffer())
		zip.close_file()
	zip.close()


# Frozen formats ------------------------------------------------------------------

## Format 6, frozen with PixelForge 0.1.0 (docs/FILE_FORMAT.md): a file using every
## feature, made once by tools/make_format_fixture.gd and never replaced.
const V6_FILE: String = "res://tests/data/v6_release.pforge"


func test_the_0_1_0_format_opens_with_everything() -> void:
	var result: LoadResult = DocumentFile.read(ProjectSettings.globalize_path(V6_FILE))
	assert_bool(result.is_ok()).override_failure_message(result.error).is_true()
	assert_array(result.warnings).is_empty()
	var document: Document = result.document
	assert_that(document.size).is_equal(Vector2i(256, 192))
	assert_str(document.preset_id).is_equal("zx_spectrum")
	assert_str(TargetCheck.target_text(document)).is_equal("zx_spectrum / screen / screen")
	assert_int(document.background_index).is_equal(1)
	assert_int(document.primary_index).is_equal(10)
	assert_int(document.secondary_index).is_equal(7)
	# Palettes and their blend.
	assert_int(document.palette_count()).is_equal(2)
	assert_int(document.active_palette).is_equal(1)
	var day: Palette = document.get_palette_at(0)
	var night: Palette = document.get_palette_at(1)
	assert_str(day.name).is_equal("Day")
	assert_int(day.size()).is_equal(16)
	assert_that(day.get_color(2)).is_equal(Color8(0xd7, 0, 0))
	assert_str(night.name).is_equal("Night")
	assert_bool(night.locked).is_true()
	assert_int(night.bit_depth).is_equal(4)
	assert_bool(document.palette_blend.enabled).is_true()
	var stops: Array[PaletteBlend.Stop] = document.palette_blend.get_stops()
	assert_int(stops.size()).is_equal(2)
	assert_object(stops[1].palette).is_same(night)
	assert_float(stops[0].hold).is_equal(2.0)
	assert_float(stops[0].fade).is_equal(1.5)
	# Cycle ranges.
	var shared: CycleRange = document.cycle_ranges.get_range(0)
	assert_int(shared.start_index).is_equal(2)
	assert_int(shared.end_index).is_equal(6)
	assert_float(shared.speed).is_equal(4.0)
	assert_int(shared.direction).is_equal(CycleRange.Direction.PING_PONG)
	assert_int(shared.mode).is_equal(CycleRange.Mode.SMOOTH)
	# Layers.
	assert_int(document.layer_count()).is_equal(4)
	var sky: Layer = document.get_layer(0)
	assert_str(sky.name).is_equal("Sky")
	assert_int(sky.get_index(40, 10)).is_equal(2)
	var hills: Layer = document.get_layer(1)
	assert_bool(hills.visible).is_false()
	assert_bool(hills.locked).is_true()
	assert_bool(hills.alpha_lock).is_true()
	assert_bool(hills.cycling_enabled).is_false()
	assert_int(hills.get_index(0, 150)).is_equal(4)
	var own: CycleRange = hills.cycle_ranges.get_range(0)
	assert_int(own.start_index).is_equal(12)
	assert_int(own.direction).is_equal(CycleRange.Direction.REVERSE)
	assert_bool(own.active).is_false()
	var title: Layer = document.get_layer(2)
	assert_int(title.kind).is_equal(Layer.Kind.TEXT)
	assert_str(title.text_style.text).is_equal("AA\nA")
	assert_int(title.text_style.source).is_equal(TextStyle.Source.EMBEDDED)
	assert_int(title.text_style.size).is_equal(4)
	assert_bool(title.text_style.outline).is_true()
	assert_that(title.text_style.position).is_equal(Vector2i(16, 24))
	assert_int(title.text_style.index).is_equal(14)
	assert_int(document.get_fonts().size()).is_equal(1)
	var font: EmbeddedFont = document.get_fonts()[0]
	assert_str(font.id).is_equal(title.text_style.font_id)
	assert_int(font.format).is_equal(EmbeddedFont.Format.BMFONT)
	assert_array(font.files.keys()).contains_exactly_in_any_order(["tiny.fnt", "tiny_0.png"])
	var trace: Layer = document.get_layer(3)
	assert_int(trace.kind).is_equal(Layer.Kind.REFERENCE)
	assert_float(trace.reference_opacity).is_equal_approx(0.25, 0.0001)
	assert_that(trace.reference_image.get_pixel(1, 1)).is_equal(Color8(51, 102, 153))
	# What the target keeps per cell.
	var cells: TargetCells = document.target_cells
	assert_that(cells.cell).is_equal(Vector2i(8, 8))
	assert_int(cells.flags[0]).is_equal(1)
	assert_int(cells.flags[33]).is_equal(1)
	assert_int(cells.flags[1]).is_equal(0)
	assert_int(cells.colors[0]).is_equal(2)
	assert_int(cells.colors[1]).is_equal(6)
	assert_int(cells.colors[66]).is_equal(9)


func test_the_0_1_0_format_saves_back_the_same() -> void:
	var source: String = ProjectSettings.globalize_path(V6_FILE)
	var document: Document = DocumentFile.read(source).document
	assert_str(DocumentFile.write(document, _path("again.pforge"))).is_empty()
	var frozen: ZIPReader = ZIPReader.new()
	frozen.open(source)
	var again: ZIPReader = ZIPReader.new()
	again.open(_path("again.pforge"))
	assert_int(MigrationChain.LATEST).override_failure_message(
		"A new format: add its own frozen file and keep this one opening.").is_greater_equal(6)
	if MigrationChain.LATEST == 6:
		assert_str(again.read_file("document.json").get_string_from_utf8()) \
			.is_equal(frozen.read_file("document.json").get_string_from_utf8())
	for at: int in 4:
		var entry: String = "layers/%03d.rg8" % at
		assert_bool(again.read_file(entry) == frozen.read_file(entry)).override_failure_message(entry).is_true()
	frozen.close()
	again.close()
