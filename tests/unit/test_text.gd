extends GdUnitTestSuite
## M4 text: fonts, the rasterizer, the Text tool, Text layers, embedded fonts and
## missing fonts.

const V2_FILE: String = "res://tests/data/v2_two_layers.pforge"
const TEMP: String = "user://test_text"

## The pixel font's "A" (assets/fonts/pixelforge8.png).
const PIXEL_A: Array[String] = ["..##....", ".####...", "##..##..", "##..##..", "######..", "##..##..",
	"##..##.."]


func before_test() -> void:
	DirAccess.make_dir_recursive_absolute(TEMP)


func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(64, 32), Palette.grayscale(16))
	document.primary_index = 5
	document.secondary_index = 9
	return EditorSession.new(document)


func _pixel_style(text: String) -> TextStyle:
	var style: TextStyle = TextStyle.new()
	style.text = text
	style.index = 5
	style.outline_index = 9
	return style


func _font(style: TextStyle) -> TextFont:
	return FontLibrary.font_for(style, null)


## Rows of an RG8 picture: "." transparent, else the index in hex.
func _rows(picture: Image) -> Array[String]:
	var rows: Array[String] = []
	for y: int in picture.get_height():
		var row: String = ""
		for x: int in picture.get_width():
			row += "%x" % IndexImage.get_index(picture, x, y) if IndexImage.get_coverage(picture, x, y) != 0 else "."
		rows.append(row)
	return rows


## The indices used by opaque pixels of a picture.
func _indices(picture: Image) -> Array[int]:
	var found: Array[int] = []
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			var index: int = IndexImage.get_index(picture, x, y)
			if IndexImage.get_coverage(picture, x, y) != 0 and not found.has(index):
				found.append(index)
	found.sort()
	return found


func _type(session: EditorSession, at: Vector2i, text: String, button: Tool.Ink = Tool.Ink.PRIMARY) -> void:
	session.tools.select(&"text")
	session.press(at, button)
	session.release(at, button)
	session.type_text(text)


func _opaque_count(picture: Image) -> int:
	var count: int = 0
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			if IndexImage.get_coverage(picture, x, y) != 0:
				count += 1
	return count


# Fonts and rasterizer -------------------------------------------------------------

func test_pixel_font_letters_are_ink_in_one_index() -> void:
	var style: TextStyle = _pixel_style("A")
	style.position = Vector2i(2, 3)
	var drawn: TextRasterizer.Result = TextRasterizer.draw(style, _font(style))
	assert_that(drawn.at).is_equal(Vector2i(2, 3))
	var expected: Array[String] = []
	for row: String in PIXEL_A:
		expected.append(row.replace("#", "5").left(6))
	assert_array(_rows(drawn.image)).is_equal(expected)


func test_bitmap_fonts_grow_by_whole_factors() -> void:
	var style: TextStyle = _pixel_style("A")
	style.size = 17
	var drawn: TextRasterizer.Result = TextRasterizer.draw(style, _font(style))
	assert_that(drawn.image.get_size()).is_equal(Vector2i(12, 14))
	assert_str(_rows(drawn.image)[0]).is_equal("....5555....")


func test_outline_rings_the_ink_in_the_other_index() -> void:
	var style: TextStyle = _pixel_style("A")
	style.outline = true
	var drawn: TextRasterizer.Result = TextRasterizer.draw(style, _font(style))
	assert_that(drawn.image.get_size()).is_equal(Vector2i(8, 9))
	assert_array(_indices(drawn.image)).is_equal([5, 9])
	assert_str(_rows(drawn.image)[0]).is_equal("..9999..")
	assert_that(drawn.at).is_equal(Vector2i(-1, -1))


func test_outline_fonts_are_thresholded_to_two_states() -> void:
	var style: TextStyle = _pixel_style("Sg&")
	style.font_id = TextStyle.SANS
	style.size = 24
	var drawn: TextRasterizer.Result = TextRasterizer.draw(style, _font(style))
	assert_array(_indices(drawn.image)).is_equal([5])
	assert_int(_opaque_count(drawn.image)).is_greater(50)


func test_spacing_lines_and_caret() -> void:
	var style: TextStyle = _pixel_style("AA\nA")
	var font: TextFont = _font(style)
	var plain: TextRasterizer.Result = TextRasterizer.draw(style, font)
	style.letter_spacing = 3
	style.line_spacing = 2
	var spaced: TextRasterizer.Result = TextRasterizer.draw(style, font)
	assert_int(spaced.image.get_width()).is_equal(plain.image.get_width() + 3)
	assert_int(spaced.image.get_height()).is_equal(plain.image.get_height() + 2)
	assert_that(TextRasterizer.caret(style, font, 0)).is_equal(Rect2i(0, 0, 1, font.line_height))
	assert_that(TextRasterizer.caret(style, font, 2).position).is_equal(Vector2i(22, 0))
	assert_that(TextRasterizer.caret(style, font, 3).position).is_equal(Vector2i(0, font.line_height + 2))
	style.text = ""
	var empty: TextRasterizer.Result = TextRasterizer.draw(style, font)
	assert_object(empty.image).is_null()
	assert_bool(empty.box.has_area()).is_true()


func test_missing_letters_come_from_sans() -> void:
	var style: TextStyle = _pixel_style("Ж")
	var drawn: TextRasterizer.Result = TextRasterizer.draw(style, _font(style))
	assert_object(drawn.image).is_not_null()


func test_image_grid_font() -> void:
	# Two 4×4 cells, "A" then "B", ink white on black (no transparency).
	var picture: Image = Image.create_empty(8, 4, false, Image.FORMAT_RGB8)
	picture.fill(Color.BLACK)
	picture.fill_rect(Rect2i(1, 0, 2, 4), Color.WHITE)
	picture.fill_rect(Rect2i(4, 1, 4, 1), Color.WHITE)
	var font: TextFont = TextFont.from_grid(picture, Vector2i(4, 4), 65, 8)
	var style: TextStyle = _pixel_style("AB")
	var drawn: TextRasterizer.Result = TextRasterizer.draw(style, font)
	# Scaled ×2: "A" is its 2 ink columns (4 pixels) from x = 2, "B" a bar from x = 8.
	assert_that(drawn.at).is_equal(Vector2i(2, 0))
	assert_array(_rows(drawn.image)).is_equal([
		"5555..........", "5555..........", "5555..55555555", "5555..55555555",
		"5555..........", "5555..........", "5555..........", "5555.........."])
	assert_object(font.glyph(67).mask).is_null()


# Font files -----------------------------------------------------------------------

func _write(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func _sans_bytes() -> PackedByteArray:
	return (ThemeDB.fallback_font as FontFile).data


func test_ttf_files_are_embedded_once_by_hash() -> void:
	_write(TEMP + "/one.ttf", _sans_bytes())
	_write(TEMP + "/two.ttf", _sans_bytes())
	var first: FontImport.Outcome = FontImport.read(TEMP + "/one.ttf")
	assert_str(first.error).is_empty()
	assert_int(first.font.format).is_equal(EmbeddedFont.Format.TTF)
	var session: EditorSession = _session()
	assert_str(session.load_font(TEMP + "/one.ttf")).is_empty()
	assert_str(session.load_font(TEMP + "/one.ttf")).is_empty()
	assert_int(session.document.get_fonts().size()).is_equal(1)
	var tool: TextTool = session.tools.get_tool(&"text") as TextTool
	assert_int(tool.fonts()[tool.font_choice].source).is_equal(TextStyle.Source.EMBEDDED)
	assert_str(FontImport.read(TEMP + "/missing.ttf").error).is_not_empty()


func test_bmfont_with_its_page() -> void:
	var page: Image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	page.fill_rect(Rect2i(0, 0, 4, 1), Color.WHITE)
	page.save_png(TEMP + "/tiny_0.png")
	_write(TEMP + "/tiny.fnt", ("info face=\"tiny\" size=4\ncommon lineHeight=4 base=4 scaleW=4 scaleH=4 pages=1\n"
		+ "page id=0 file=\"tiny_0.png\"\nchars count=1\n"
		+ "char id=65 x=0 y=0 width=4 height=4 xoffset=0 yoffset=0 xadvance=5 page=0 chnl=15\n").to_utf8_buffer())
	var outcome: FontImport.Outcome = FontImport.read(TEMP + "/tiny.fnt")
	assert_str(outcome.error).is_empty()
	assert_array(outcome.font.files.keys()).contains(["tiny.fnt", "tiny_0.png"])
	var document: Document = Document.create(Vector2i(16, 16))
	document.add_font(outcome.font)
	var style: TextStyle = _pixel_style("A")
	style.source = TextStyle.Source.EMBEDDED
	style.font_id = outcome.font.id
	style.size = 4
	var font: TextFont = FontLibrary.font_for(style, document)
	assert_object(font).is_not_null()
	assert_object(font.glyph(65).mask).is_not_null()
	_write(TEMP + "/binary.fnt", PackedByteArray([66, 77, 70, 3, 0]))
	assert_str(FontImport.read(TEMP + "/binary.fnt").error).contains("Binary")


# Text tool ------------------------------------------------------------------------

func test_typing_and_enter_rasterize_into_the_active_layer_as_one_step() -> void:
	var session: EditorSession = _session()
	_type(session, Vector2i(4, 4), "Hi")
	assert_bool(session.is_editing_text()).is_true()
	# Nothing on the layer until Enter: the overlay shows it.
	assert_int(_opaque_count(session.get_active_layer().get_image())).is_equal(0)
	assert_object(session.text_editing.drawn.image).is_not_null()
	var steps: int = session.undo_stack.undo_count()
	assert_str(session.commit_text()).is_empty()
	var picture: Image = session.get_active_layer().get_image()
	assert_array(_indices(picture)).is_equal([5])
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 1)
	session.undo()
	assert_int(_opaque_count(session.get_active_layer().get_image())).is_equal(0)


func test_editing_keys_and_cancel() -> void:
	var session: EditorSession = _session()
	_type(session, Vector2i(0, 0), "abd")
	session.move_text_caret(-1)
	session.type_text("c")
	session.move_text_caret_to_line_edge(true)
	session.type_text("\nx")
	session.erase_text(true)
	session.move_text_caret_to_line_edge(false)
	session.erase_text(true)
	assert_str(session.text_editing.style.text).is_equal("abcd")
	session.cancel_text()
	assert_bool(session.is_editing_text()).is_false()
	assert_int(_opaque_count(session.get_active_layer().get_image())).is_equal(0)


func test_right_button_swaps_ink_and_outline() -> void:
	var session: EditorSession = _session()
	(session.tools.get_tool(&"text") as TextTool).outline = true
	_type(session, Vector2i(2, 2), "A", Tool.Ink.SECONDARY)
	session.commit_text()
	assert_array(_indices(session.get_active_layer().get_image())).is_equal([5, 9])
	var layer: Layer = session.get_active_layer()
	assert_int(layer.get_index(4, 2)).is_equal(9)
	assert_int(layer.get_index(4, 1)).is_equal(5)


func test_text_is_clipped_by_the_selection() -> void:
	var session: EditorSession = _session()
	var mask: SelectionMask = SelectionMask.new(session.document.size)
	mask.select_rect(Rect2i(0, 0, 3, 32))
	session.set_selection(mask, "Select")
	_type(session, Vector2i(0, 0), "A")
	session.commit_text()
	var picture: Image = session.get_active_layer().get_image()
	assert_int(_opaque_count(picture.get_region(Rect2i(3, 0, 61, 32)))).is_equal(0)
	assert_int(_opaque_count(picture)).is_greater(0)


func test_options_while_typing_redraw_the_text() -> void:
	var session: EditorSession = _session()
	_type(session, Vector2i(0, 0), "A")
	var small: Vector2i = session.text_editing.drawn.image.get_size()
	var tool: TextTool = session.tools.get_tool(&"text") as TextTool
	tool.size = 16
	session.apply_text_options()
	assert_that(session.text_editing.drawn.image.get_size()).is_equal(small * 2)


func test_another_tool_commits_the_text() -> void:
	var session: EditorSession = _session()
	_type(session, Vector2i(0, 0), "A")
	session.tools.select(&"pencil")
	session.press(Vector2i(60, 30), Tool.Ink.PRIMARY)
	session.release(Vector2i(60, 30), Tool.Ink.PRIMARY)
	assert_bool(session.is_editing_text()).is_false()
	assert_int(_opaque_count(session.get_active_layer().get_image())).is_greater(10)


# Text layers ----------------------------------------------------------------------

func _text_layer(session: EditorSession, text: String) -> Layer:
	(session.tools.get_tool(&"text") as TextTool).output = TextTool.Output.TEXT_LAYER
	_type(session, Vector2i(4, 4), text)
	session.commit_text()
	return session.get_active_layer()


func test_text_layer_keeps_its_text_and_is_one_step() -> void:
	var session: EditorSession = _session()
	var layer: Layer = _text_layer(session, "Hi")
	assert_int(session.document.layer_count()).is_equal(2)
	assert_int(layer.kind).is_equal(Layer.Kind.TEXT)
	assert_str(layer.text_style.text).is_equal("Hi")
	assert_that(layer.text_style.position).is_equal(Vector2i(4, 4))
	assert_bool(layer.is_paintable()).is_false()
	assert_int(_opaque_count(layer.get_image())).is_greater(0)
	session.undo()
	assert_int(session.document.layer_count()).is_equal(1)


func test_clicking_a_text_layer_edits_its_text() -> void:
	var session: EditorSession = _session()
	var layer: Layer = _text_layer(session, "Hi")
	var before: int = _opaque_count(layer.get_image())
	session.press(Vector2i(6, 6), Tool.Ink.PRIMARY)
	session.release(Vector2i(6, 6), Tool.Ink.PRIMARY)
	assert_object(session.text_editing.layer).is_same(layer)
	session.type_text("!!")
	# Drawn on the layer at once.
	assert_int(_opaque_count(layer.get_image())).is_greater(before)
	session.commit_text()
	assert_str(layer.text_style.text).is_equal("Hi!!")
	assert_int(session.document.layer_count()).is_equal(2)
	session.undo()
	assert_str(layer.text_style.text).is_equal("Hi")
	assert_int(_opaque_count(layer.get_image())).is_equal(before)


func test_cancelled_edit_puts_the_layer_back() -> void:
	var session: EditorSession = _session()
	var layer: Layer = _text_layer(session, "Hi")
	var before: Image = layer.get_image().duplicate() as Image
	session.press(Vector2i(6, 6), Tool.Ink.PRIMARY)
	session.release(Vector2i(6, 6), Tool.Ink.PRIMARY)
	session.erase_text(true)
	session.cancel_text()
	assert_bool(IndexImage.same(before, layer.get_image())).is_true()


func test_convert_text_layer_to_pixel_layer() -> void:
	var session: EditorSession = _session()
	var layer: Layer = _text_layer(session, "Hi")
	var pixels: Image = layer.get_image().duplicate() as Image
	assert_str(session.convert_text_layer()).is_empty()
	assert_int(layer.kind).is_equal(Layer.Kind.PIXEL)
	assert_object(layer.text_style).is_null()
	assert_bool(IndexImage.same(pixels, layer.get_image())).is_true()
	session.undo()
	assert_int(layer.kind).is_equal(Layer.Kind.TEXT)
	assert_str(layer.text_style.text).is_equal("Hi")
	session.get_active_layer().kind = Layer.Kind.PIXEL
	assert_str(session.convert_text_layer()).is_not_empty()


func test_rasterizing_onto_a_locked_layer_makes_a_text_layer_instead() -> void:
	var session: EditorSession = _session()
	session.get_active_layer().locked = true
	_type(session, Vector2i(0, 0), "A")
	assert_str(session.commit_text()).contains("Text layer")
	assert_int(session.get_active_layer().kind).is_equal(Layer.Kind.TEXT)


# Missing fonts and files ------------------------------------------------------------

func test_missing_font_keeps_pixels_warns_and_falls_back_when_edited() -> void:
	var session: EditorSession = _session()
	var layer: Layer = _text_layer(session, "Hi")
	var style: TextStyle = layer.text_style.clone()
	style.source = TextStyle.Source.SYSTEM
	style.font_id = "No Such Font 1234"
	layer.text_style = style
	var pixels: Image = layer.get_image().duplicate() as Image
	assert_int(session.missing_font_warnings().size()).is_equal(1)
	var heard: Array[String] = []
	session.problem_found.connect(func(problem: String) -> void: heard.append(problem))
	session.press(Vector2i(6, 6), Tool.Ink.PRIMARY)
	session.release(Vector2i(6, 6), Tool.Ink.PRIMARY)
	assert_int(heard.size()).is_equal(1)
	assert_str(session.text_editing.style.font_id).is_equal(TextStyle.PIXEL)
	# Until it is committed, the layer still has its old font.
	session.cancel_text()
	assert_str(layer.text_style.font_id).is_equal("No Such Font 1234")
	assert_bool(IndexImage.same(pixels, layer.get_image())).is_true()


func test_text_layers_and_fonts_survive_saving() -> void:
	_write(TEMP + "/one.ttf", _sans_bytes())
	var session: EditorSession = _session()
	session.load_font(TEMP + "/one.ttf")
	var layer: Layer = _text_layer(session, "Hello\nthere")
	layer.text_style.outline = true
	var path: String = ProjectSettings.globalize_path(TEMP + "/saved.pforge")
	assert_str(session.save(path)).is_empty()
	var loaded: LoadResult = DocumentFile.read(path)
	assert_bool(loaded.is_ok()).is_true()
	var document: Document = loaded.document
	var back: Layer = document.get_layer(1)
	assert_int(back.kind).is_equal(Layer.Kind.TEXT)
	assert_bool(back.text_style.equals(layer.text_style)).is_true()
	assert_bool(IndexImage.same(back.get_image(), layer.get_image())).is_true()
	assert_int(document.get_fonts().size()).is_equal(1)
	assert_bool(document.get_fonts()[0].main_bytes() == _sans_bytes()).is_true()
	assert_int(back.text_style.source).is_equal(TextStyle.Source.EMBEDDED)


func test_format_2_documents_still_open() -> void:
	var loaded: LoadResult = DocumentFile.read(ProjectSettings.globalize_path(V2_FILE))
	assert_bool(loaded.is_ok()).is_true()
	assert_int(loaded.document.layer_count()).is_equal(2)
	assert_int(loaded.document.get_layer(1).get_index(3, 4)).is_equal(9)
	assert_int(loaded.document.get_fonts().size()).is_equal(0)


# Main screen ----------------------------------------------------------------------

func _key(keycode: Key, unicode: int = 0, shift: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.unicode = unicode
	event.pressed = true
	event.shift_pressed = shift
	return event


func test_main_screen_routes_keys_to_the_text_and_shows_the_overlay() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	var session: EditorSession = screen.session
	_type(session, Vector2i(1, 1), "")
	assert_bool(screen.canvas_area.text_overlay.visible).is_true()
	# "b" types instead of choosing the Pencil, "x" instead of swapping colours.
	assert_bool(screen.handle_text_key(_key(KEY_B, "b".unicode_at(0)))).is_true()
	assert_bool(screen.handle_text_key(_key(KEY_X, "x".unicode_at(0)))).is_true()
	assert_bool(screen.handle_text_key(_key(KEY_ENTER, 0, true))).is_true()
	assert_str(session.text_editing.style.text).is_equal("bx\n")
	assert_str(session.tools.active_tool.id).is_equal("text")
	screen.handle_text_key(_key(KEY_ENTER))
	assert_bool(session.is_editing_text()).is_false()
	assert_bool(screen.canvas_area.text_overlay.visible).is_false()
	assert_int(screen.toolbox.get_child_count()).is_equal(10)
