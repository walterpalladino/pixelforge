extends SceneTree
## Saves tests/data/vN_release.pforge: one document using every feature the .pforge
## format keeps, in the current format (MigrationChain.LATEST). Run once when a
## release freezes a format version (docs/FILE_FORMAT.md); test_document_file.gd
## opens the file and checks every field, so later versions must keep opening it.
## It never replaces an existing file: a frozen file is what older PixelForge
## versions wrote, and must stay so.
##   "$GODOT_BIN" --headless --path . --script res://tools/make_format_fixture.gd

const FOLDER: String = "res://tests/data"


func _initialize() -> void:
	var path: String = ProjectSettings.globalize_path("%s/v%d_release.pforge" % [FOLDER, MigrationChain.LATEST])
	if FileAccess.file_exists(path):
		printerr("%s exists: frozen files are never replaced." % path)
		quit(1)
		return
	var document: Document = make()
	var problem: String = DocumentFile.write(document, path)
	if not problem.is_empty():
		printerr(problem)
		quit(1)
		return
	print("Saved ", path)
	quit(0)


## The document: a ZX Spectrum screen with
## - two palettes (Day, Night; Night locked, 4 bits) blended over time;
## - a document cycle range and a layer's own range;
## - a pixel layer, a locked hidden one with alpha lock and cycling off, a Text
##   layer in an embedded BMFont font with an outline, and a Reference layer;
## - per-cell FLASH flags and ink and paper;
## - its own primary, secondary and background indices and the active palette.
static func make() -> Document:
	var profile: TargetProfile = TargetProfiles.find(ZxSpectrumProfile.ID)
	var document: Document = profile.make_document(&"screen", &"screen")
	document.preset_id = &"zx_spectrum"
	var day: Palette = document.get_palette()
	day.name = "Day"
	day.locked = false
	var night: Palette = day.clone()
	night.name = "Night"
	for index: int in night.size():
		night.set_color(index, night.get_color(index).darkened(0.5))
	night.bit_depth = 4
	night.locked = true
	document.add_palette(night)
	document.palette_blend.add_stop(PaletteBlend.Stop.new(day, 2.0, 1.5))
	document.palette_blend.add_stop(PaletteBlend.Stop.new(night, 3.0, 0.5))
	document.palette_blend.enabled = true
	document.active_palette = 1
	document.background_index = 1
	document.primary_index = 10
	document.secondary_index = 7
	document.cycle_ranges.add(CycleRange.create(2, 6, 4.0, CycleRange.Direction.PING_PONG, CycleRange.Mode.SMOOTH))
	var bottom: Layer = document.get_layer(0)
	bottom.name = "Sky"
	for x: int in 256:
		for y: int in 64:
			bottom.set_pixel(x, y, 1 + (x / 32) % 7)
	var hills: Layer = document.new_layer("Hills")
	hills.get_image().fill_rect(Rect2i(0, 120, 256, 72), IndexImage.encode(4, IndexImage.OPAQUE))
	hills.alpha_lock = true
	hills.cycling_enabled = false
	hills.use_document_ranges = false
	var own: CycleRange = CycleRange.create(12, 14, 1.5, CycleRange.Direction.REVERSE)
	own.active = false
	hills.cycle_ranges.add(own)
	hills.visible = false
	hills.locked = true
	document.add_layer(hills)
	var font: EmbeddedFont = _font()
	document.add_font(font)
	var words: Layer = document.new_layer("Title", Layer.Kind.TEXT)
	var style: TextStyle = TextStyle.new()
	style.text = "AA\nA"
	style.source = TextStyle.Source.EMBEDDED
	style.font_id = font.id
	style.size = 4
	style.letter_spacing = 1
	style.line_spacing = 2
	style.outline = true
	style.position = Vector2i(16, 24)
	style.index = 14
	style.outline_index = 0
	words.text_style = style
	words.get_image().fill_rect(Rect2i(16, 24, 9, 4), IndexImage.encode(14, IndexImage.OPAQUE))
	document.add_layer(words)
	var trace: Layer = document.new_layer("Trace", Layer.Kind.REFERENCE)
	var picture: Image = Image.create_empty(8, 6, false, Image.FORMAT_RGBA8)
	picture.fill(Color8(51, 102, 153))
	trace.reference_image = picture
	trace.reference_opacity = 0.25
	document.add_layer(trace)
	var cells: TargetCells = TargetCells.make(document.size, Vector2i(8, 8), 2)
	cells.set_flags(0, 1)
	cells.set_flags(33, 1)
	cells.set_colors(0, PackedInt32Array([2, 6]))
	cells.set_colors(33, PackedInt32Array([9, 0]))
	document.set_target_cells(cells)
	return document


## A one-character BMFont ("A", 4 × 4), its .fnt and page.
static func _font() -> EmbeddedFont:
	var page: Image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	page.fill_rect(Rect2i(0, 0, 4, 1), Color.WHITE)
	page.fill_rect(Rect2i(0, 0, 1, 4), Color.WHITE)
	var font: EmbeddedFont = EmbeddedFont.new()
	font.name = "tiny"
	font.format = EmbeddedFont.Format.BMFONT
	font.main_file = "tiny.fnt"
	font.files["tiny.fnt"] = ("info face=\"tiny\" size=4\ncommon lineHeight=4 base=4 scaleW=4 scaleH=4 pages=1\n"
		+ "page id=0 file=\"tiny_0.png\"\nchars count=1\n"
		+ "char id=65 x=0 y=0 width=4 height=4 xoffset=0 yoffset=0 xadvance=5 page=0 chnl=15\n").to_utf8_buffer()
	font.files["tiny_0.png"] = page.save_png_to_buffer()
	font.update_id()
	return font
