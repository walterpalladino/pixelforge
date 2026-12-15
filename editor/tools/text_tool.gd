class_name TextTool
extends Tool
## Text (T): click to start typing there; Enter commits, Shift+Enter starts a new
## line, Esc cancels. The left button writes in the primary index with the
## outline in the secondary; the right button the other way round. Clicking an
## active Text layer edits its text instead.
##
## The text is drawn with the font's coverage thresholded at half: only the ink
## index (and the outline index, when on) is written. Output "Rasterize" paints it
## into the active layer; "Text layer" adds a layer that keeps the text editable.

enum Output { RASTERIZE, TEXT_LAYER }

const OUTPUT_NAMES: PackedStringArray = ["Rasterize", "Text layer"]

## Asks the UI for a font file to load into the document.
signal font_file_requested

## Index into fonts().
var font_choice: int = 0:
	set(value):
		font_choice = clampi(value, 0, maxi(0, _choices.size() - 1))
var size: int = 8:
	set(value):
		size = clampi(value, TextStyle.MIN_SIZE, TextStyle.MAX_SIZE)
var letter_spacing: int = 0:
	set(value):
		letter_spacing = clampi(value, TextStyle.MIN_SPACING, TextStyle.MAX_SPACING)
var line_spacing: int = 0:
	set(value):
		line_spacing = clampi(value, TextStyle.MIN_SPACING, TextStyle.MAX_SPACING)
var outline: bool = false
var output: Output = Output.RASTERIZE

var _choices: Array[FontLibrary.Choice] = FontLibrary.choices(null)


func _init() -> void:
	id = &"text"
	label = "Text"
	key = KEY_T


## The fonts on offer, for `document` (its embedded fonts are listed too).
func refresh_fonts(document: Document) -> void:
	var chosen: FontLibrary.Choice = _choices[font_choice] if font_choice < _choices.size() else null
	_choices = FontLibrary.choices(document)
	font_choice = 0
	if chosen != null:
		select_font(chosen.source, chosen.font_id)


func fonts() -> Array[FontLibrary.Choice]:
	return _choices.duplicate()


## Chooses a font in the list; whether it is there.
func select_font(source: TextStyle.Source, font_id: String) -> bool:
	for at: int in _choices.size():
		if _choices[at].source == source and _choices[at].font_id == font_id:
			font_choice = at
			return true
	return false


func get_options() -> Array[ToolOption]:
	var names: PackedStringArray = PackedStringArray()
	for choice: FontLibrary.Choice in _choices:
		names.append(choice.label)
	var options: Array[ToolOption] = [
		ToolOption.choice("Font", self, &"font_choice", names),
		ToolOption.action("Load font…", self, &"request_font_file"),
		ToolOption.number("Size", self, &"size", TextStyle.MIN_SIZE, TextStyle.MAX_SIZE, "px"),
		ToolOption.number("Letter spacing", self, &"letter_spacing", TextStyle.MIN_SPACING, TextStyle.MAX_SPACING),
		ToolOption.number("Line spacing", self, &"line_spacing", TextStyle.MIN_SPACING, TextStyle.MAX_SPACING),
		ToolOption.toggle("Outline (other index)", self, &"outline"),
		ToolOption.choice("Output", self, &"output", OUTPUT_NAMES),
	]
	return options


func request_font_file() -> void:
	font_file_requested.emit()


## Gives `style` this tool's font, size, spacing and outline.
func apply_to(style: TextStyle) -> void:
	if font_choice < _choices.size():
		style.source = _choices[font_choice].source
		style.font_id = _choices[font_choice].font_id
	style.size = size
	style.letter_spacing = letter_spacing
	style.line_spacing = line_spacing
	style.outline = outline


## Shows `style`'s settings in the options (when a Text layer is edited).
func take_from(style: TextStyle) -> void:
	select_font(style.source, style.font_id)
	size = style.size
	letter_spacing = style.letter_spacing
	line_spacing = style.line_spacing
	outline = style.outline


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	session.begin_text(pixel, button)
