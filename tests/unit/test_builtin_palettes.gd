extends GdUnitTestSuite
## The built-in palettes, the .hex parser, choosing a palette for a new document
## and swapping the active palette for a built-in one.

const SIZES: Dictionary[StringName, int] = {
	&"game_boy": 4, &"cga_mode4_p1_high": 4, &"cga_mode4_p0_high": 4, &"zx_spectrum": 16, &"c64_pepto": 16,
	&"c64_colodore": 16, &"ega": 16, &"pico8": 16, &"db16": 16, &"db32": 32,
	&"amstrad_cpc": 27, &"nes": 55, &"vga_mode13h": 256,
}


func test_every_builtin_palette_loads_with_its_size() -> void:
	var entries: Array[BuiltinPalettes.Entry] = BuiltinPalettes.all()
	assert_int(entries.size()).is_equal(SIZES.size())
	for entry: BuiltinPalettes.Entry in entries:
		var palette: Palette = BuiltinPalettes.make(entry.id)
		assert_object(palette).override_failure_message(entry.file).is_not_null()
		assert_int(palette.size()).override_failure_message(entry.label).is_equal(SIZES[entry.id])
		assert_str(palette.name).is_equal(entry.label)
		assert_int(palette.bit_depth).is_equal(entry.bit_depth)
		assert_bool(palette.locked).is_equal(entry.locked)
		# Snapping to the palette's own depth changes none of its colours.
		for at: int in palette.size():
			assert_that(Palette.snap(palette.get_color(at), palette.bit_depth)).is_equal(palette.get_color(at))
	assert_object(BuiltinPalettes.make(&"nothing")).is_null()


func test_generated_palettes_follow_the_hardware() -> void:
	var zx: Palette = BuiltinPalettes.make(&"zx_spectrum")
	assert_str(zx.get_color(1).to_html(false)).is_equal("0000d7")
	assert_str(zx.get_color(2).to_html(false)).is_equal("d70000")
	assert_str(zx.get_color(14).to_html(false)).is_equal("ffff00")
	var cpc: Palette = BuiltinPalettes.make(&"amstrad_cpc")
	assert_str(cpc.get_color(13).to_html(false)).is_equal("808080")
	assert_str(cpc.get_color(26).to_html(false)).is_equal("ffffff")
	assert_str(cpc.get_color(18).to_html(false)).is_equal("00ff00")
	var vga: Palette = BuiltinPalettes.make(&"vga_mode13h")
	assert_str(vga.get_color(6).to_html(false)).is_equal("aa5500")
	assert_str(vga.get_color(16).to_html(false)).is_equal("000000")
	assert_str(vga.get_color(31).to_html(false)).is_equal("ffffff")
	assert_str(vga.get_color(32).to_html(false)).is_equal("0000ff")
	assert_str(vga.get_color(40).to_html(false)).is_equal("ff0000")
	assert_str(vga.get_color(255).to_html(false)).is_equal("000000")


func test_hex_parser() -> void:
	var colors: PackedColorArray = HexPalette.parse("#FF0000\n\n00ff00 \r\n0000ff")
	assert_that(colors).is_equal(PackedColorArray([Color.RED, Color(0, 1, 0), Color.BLUE]))
	assert_that(HexPalette.parse(HexPalette.format(colors))).is_equal(colors)
	assert_str(HexPalette.format(colors)).is_equal("ff0000\n00ff00\n0000ff\n")
	assert_bool(HexPalette.parse("ff0000\nnot a colour").is_empty()).is_true()
	assert_bool(HexPalette.parse("fff").is_empty()).is_true()


func test_presets_suggest_palettes() -> void:
	assert_str(BuiltinPalettes.for_preset(&"c64_hires")).is_equal("c64_pepto")
	assert_str(BuiltinPalettes.for_preset(&"zx_spectrum")).is_equal("zx_spectrum")
	assert_str(BuiltinPalettes.for_preset(&"vga_13h")).is_equal("vga_mode13h")
	assert_str(BuiltinPalettes.for_preset(&"qvga")).is_empty()


func test_dialog_suggests_and_reports_the_palette() -> void:
	var dialog: NewDocumentDialog = auto_free(NewDocumentDialog.new())
	var seen: Array[String] = []
	dialog.create_requested.connect(func(_size: Vector2i, _preset: CanvasPreset, palette: Palette) -> void:
		seen.append(palette.name if palette != null else "greys"))
	dialog.select_preset(&"c64_multicolor")
	assert_str(dialog.get_palette_id()).is_equal("c64_pepto")
	dialog.select_palette(&"c64_colodore")
	dialog.confirmed.emit()
	# A preset with no machine palette leaves the choice alone.
	dialog.select_preset(&"qvga")
	assert_str(dialog.get_palette_id()).is_equal("c64_colodore")
	dialog.select_palette(&"")
	dialog.confirmed.emit()
	assert_array(seen).is_equal(["C64 (Colodore)", "greys"])


func test_new_document_takes_the_palette() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	session.new_document(Vector2i(16, 16), null, BuiltinPalettes.make(&"pico8"))
	assert_str(session.document.get_palette().name).is_equal("PICO-8")
	assert_bool(session.document.get_palette().locked).is_true()
	session.new_document(Vector2i(16, 16))
	assert_int(session.document.get_palette().size()).is_equal(16)
	assert_str(session.document.get_palette().name).is_equal("Greys")


func test_using_a_smaller_builtin_moves_pixels_to_the_nearest_colour() -> void:
	var document: Document = Document.create(Vector2i(4, 1), Palette.grayscale(16))
	var layer: Layer = document.get_layer(0)
	layer.set_pixel(0, 0, 2)
	layer.set_pixel(1, 0, 15)
	document.primary_index = 14
	var session: EditorSession = EditorSession.new(document)
	session.set_palette_locked(true)
	# Allowed on a locked palette: it is replaced, not edited.
	assert_str(session.use_builtin_palette(&"game_boy")).is_empty()
	var palette: Palette = document.get_palette()
	assert_int(palette.size()).is_equal(4)
	assert_str(palette.name).is_equal("Game Boy")
	assert_int(layer.get_index(0, 0)).is_equal(2)
	assert_int(layer.get_index(1, 0)).is_equal(3)
	assert_int(document.primary_index).is_equal(3)
	session.undo()
	assert_int(palette.size()).is_equal(16)
	assert_str(palette.name).is_equal("Greys")
	assert_bool(palette.locked).is_true()
	assert_int(layer.get_index(1, 0)).is_equal(15)
	assert_int(document.primary_index).is_equal(14)
	assert_str(session.use_builtin_palette(&"nothing")).is_not_empty()


func test_c64_versions_swap_without_touching_indices() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(4, 4), BuiltinPalettes.make(&"c64_pepto")))
	var layer: Layer = session.document.get_layer(0)
	layer.set_pixel(1, 1, 7)
	assert_str(session.use_builtin_palette(&"c64_colodore")).is_empty()
	var palette: Palette = session.document.get_palette()
	assert_str(palette.name).is_equal("C64 (Colodore)")
	assert_str(palette.get_color(7).to_html(false)).is_equal("edf171")
	assert_int(layer.get_index(1, 1)).is_equal(7)
	assert_str(session.undo_stack.undo_label()).is_equal("Use C64 (Colodore)")
	session.undo()
	assert_str(palette.name).is_equal("C64 (Pepto)")
	assert_str(palette.get_color(7).to_html(false)).is_equal("b8c76f")
	# Using the palette already there makes no undo step.
	assert_str(session.use_builtin_palette(&"c64_pepto")).is_empty()
	assert_int(session.undo_stack.undo_count()).is_equal(0)


func test_undoing_a_colour_edit_keeps_the_lock_set_since() -> void:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(4, 4), Palette.grayscale(4)))
	assert_str(session.set_palette_color(1, Color.RED)).is_empty()
	session.set_palette_locked(true)
	session.undo()
	var palette: Palette = session.document.get_palette()
	assert_that(palette.get_color(1)).is_equal(Palette.grayscale(4).get_color(1))
	assert_bool(palette.locked).is_true()


func test_both_cga_mode4_palettes() -> void:
	var cyan: Palette = BuiltinPalettes.make(&"cga_mode4_p1_high")
	var yellow: Palette = BuiltinPalettes.make(&"cga_mode4_p0_high")
	var cyan_colors: PackedStringArray = []
	var yellow_colors: PackedStringArray = []
	for at: int in 4:
		cyan_colors.append(cyan.get_color(at).to_html(false))
		yellow_colors.append(yellow.get_color(at).to_html(false))
	assert_array(Array(cyan_colors)).is_equal(["000000", "55ffff", "ff55ff", "ffffff"])
	assert_array(Array(yellow_colors)).is_equal(["000000", "55ff55", "ff5555", "ffff55"])
	# Palette 0 is listed right after palette 1.
	var ids: Array[StringName] = []
	for entry: BuiltinPalettes.Entry in BuiltinPalettes.all():
		ids.append(entry.id)
	assert_int(ids.find(&"cga_mode4_p0_high")).is_equal(ids.find(&"cga_mode4_p1_high") + 1)
