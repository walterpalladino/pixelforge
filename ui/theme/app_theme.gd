class_name AppTheme
extends RefCounted
## The editor's themes (D-06). Each is retro.tres with its colours exchanged: the
## file is drawn in one set of base colours, and every style box, colour and icon
## that uses one of them takes the theme's colour for that role instead.
##
## Ported from TweenVision's AppTheme. "Retro" (the default) is the Amiga-era
## look: light grey bars and buttons, black writing, white fields, selection shown
## inverted, a black workspace. "Dark" is its night version, offered in
## Preferences (M6-07, M6-08).

const DEFAULT: String = "Retro"
const DARK: String = "Dark"
## What each of a theme's four colours is for, in the order of Colors.list().
const ROLES: Array[String] = ["Menu", "Text", "Background", "Accent"]
const BASE: Theme = preload("res://ui/theme/retro.tres")

## The base colours retro.tres is drawn in (menu, text, background, accent and
## the surround), and the colour of disabled things in it.
const _BASE_COLORS: Array[Color] = [Color8(232, 200, 168), Color8(32, 16, 8), Color8(246, 224, 198),
	Color8(228, 140, 68), Color8(70, 60, 52)]
const _FADED: Color = Color8(176, 136, 100)
## How far a raised box's edge goes from the menu colour towards white (its top
## and left) or black (its right and bottom), when the outline is not already
## that side's colour (M3-L6).
const _BEVEL: float = 0.8
## Boxes that stay flat though they would be raised: under open menus a raised
## box does not help reading.
const _FLAT: Array[String] = ["PopupMenu"]
## The raised box's picture: 1-pixel edges round a flat middle, big enough that a
## smooth (linear) stretch, as in a separate window, still fills it flat.
const _RAISED_SIZE: int = 16
## Menu, text, background, accent and the area around the canvas.
const _THEMES: Dictionary[String, Array] = {
	DEFAULT: [Color8(170, 170, 170), Color8(0, 0, 0), Color8(255, 255, 255), Color8(0, 0, 0), Color8(0, 0, 0)],
	DARK: [Color8(68, 68, 68), Color8(238, 238, 238), Color8(24, 24, 24), Color8(102, 136, 187), Color8(12, 12, 12)],
}
## The size of Godot's own font, used when the pixel font is turned off: the
## pixel font's size, so the window still fits 1280 × 720 at 2×.
const PLAIN_FONT_SIZE: int = 8
## The lowest contrast for text, from the web's accessibility rules.
const _READABLE: float = 4.5
## The theme colour of links in long text (RichTextLabel has none of its own).
const LINK_COLOR: StringName = &"link_color"
const _HOVERED: Array[String] = ["font_hover_color", "icon_hover_color"]
## Writing that is on the background colour, not on the menu colour.
const _ON_BACKGROUND: Dictionary[String, Array] = {
	"Button": _HOVERED,
	"CellButton": _HOVERED,
	"FlatButton": _HOVERED,
	"OptionButton": _HOVERED,
	"MenuBar": _HOVERED,
	"ItemList": ["font_color"],
	"LineEdit": ["font_color", "caret_color"],
	"ProgressBar": ["font_color"],
	"TextEdit": ["font_color", "font_readonly_color"],
	"TooltipLabel": ["font_color"],
	"Tree": ["font_color"],
}
## Writing that is on the accent colour.
const _ON_ACCENT: Dictionary[String, Array] = {
	"LineEdit": ["font_selected_color"],
	"TitleLabel": ["font_color"],
	"Window": ["title_color"],
}

## The pictures of the icons in retro.tres.
static var _pictures: Dictionary[Texture2D, Image] = {}
static var _made: Dictionary[String, Theme] = {}


## The colours of one theme.
class Colors:
	extends RefCounted

	var menu: Color
	var text: Color
	var background: Color
	var accent: Color
	## Around the canvas.
	var surround: Color

	## From four colours in the order of ROLES, and the surround.
	static func from_list(colors: Array[Color]) -> Colors:
		var made: Colors = Colors.new()
		made.menu = colors[0]
		made.text = colors[1]
		made.background = colors[2]
		made.accent = colors[3]
		made.surround = colors[4] if colors.size() > 4 else colors[1]
		return made

	func list() -> Array[Color]:
		return [menu, text, background, accent, surround]

	## For what is disabled.
	func faded() -> Color:
		return menu.lerp(text, 0.4)

	## The top and left edges of raised boxes, and their right and bottom ones
	## (M3-L6). A dark outline (Retro) stays on the right and bottom, with light
	## edges at the top and left; a light outline (Dark) stays at the top and left,
	## with dark edges on the right and bottom.
	func light_edge() -> Color:
		return text if _outline_is_light() else menu.lerp(Color.WHITE, AppTheme._BEVEL)

	func dark_edge() -> Color:
		return menu.lerp(Color.BLACK, AppTheme._BEVEL) if _outline_is_light() else text

	func _outline_is_light() -> bool:
		return text.get_luminance() > menu.get_luminance()

	## The text colour, or whichever colour reads best if that one is too close.
	func ink_on(paper: Color) -> Color:
		if AppTheme.contrast(text, paper) >= _READABLE:
			return text
		var best: Color = text
		for color: Color in list():
			if AppTheme.contrast(color, paper) > AppTheme.contrast(best, paper):
				best = color
		return best


## The pixel icon assets/icons/ui/<id>.png, or null when there is none. The art
## is white on clear, so the button's icon colours tint it with the theme.
static func icon(id: StringName) -> Texture2D:
	var path: String = "res://assets/icons/ui/%s.png" % id
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## Gives a dropdown's item icons the list's text colour each time it opens: icons
## are white and buttons tint them, but list items do not. The highlighted item
## takes the highlight's text colour.
static func tint_item_icons(button: OptionButton) -> void:
	var popup: PopupMenu = button.get_popup()
	var tint: Callable = func(focused: int) -> void:
		var color: Color = popup.get_theme_color(&"font_color")
		var hover: Color = popup.get_theme_color(&"font_hover_color")
		for at: int in popup.item_count:
			popup.set_item_icon_modulate(at, hover if at == focused else color)
	popup.about_to_popup.connect(func() -> void: tint.call(popup.get_focused_item()))
	popup.id_focused.connect(func(id: int) -> void: tint.call(popup.get_item_index(id)))


static func names() -> Array[String]:
	return _THEMES.keys()


static func colors_of(theme_name: String) -> Colors:
	var colors: Array[Color] = []
	colors.assign(_THEMES[theme_name] if _THEMES.has(theme_name) else _THEMES[DEFAULT])
	return Colors.from_list(colors)


## From 1 for the same brightness to 21 for black and white.
static func contrast(a: Color, b: Color) -> float:
	var first: float = _brightness(a) + 0.05
	var second: float = _brightness(b) + 0.05
	return maxf(first, second) / minf(first, second)


## The theme with this name (the default for an unknown one), made once. Without
## `pixel_font` it writes in Godot's own font instead of the pixel font (D-04).
static func named(theme_name: String, pixel_font: bool = true) -> Theme:
	var known: String = theme_name if _THEMES.has(theme_name) else DEFAULT
	var key: String = known if pixel_font else known + " plain"
	if not _made.has(key):
		var made: Theme = make(colors_of(known))
		if not pixel_font:
			made.default_font = ThemeDB.fallback_font
			made.default_font_size = PLAIN_FONT_SIZE
			made.set_font_size(&"title_font_size", &"Window", PLAIN_FONT_SIZE)
		_made[key] = made
	return _made[key]


static func make(colors: Colors) -> Theme:
	var made: Theme = BASE.duplicate()
	_exchange_colors(made, colors)
	_exchange_boxes(made, colors)
	_exchange_icons(made, colors)
	_style_documents(made, colors)
	_style_color_picker(made, colors)
	return made


## Godot's ColorPicker (the palette editor) draws its mode buttons (RGB, HSV,
## Linear) with TabContainer's tab boxes, which retro.tres has none of: they took
## Godot's dark ones, dark writing on dark. They take the buttons' boxes instead,
## the chosen mode pressed. Its "Screen Recording permission missing!" link (macOS,
## for the eyedropper) takes the writing colour, and its underline goes below the
## pixel font's letters: on their baseline row it reads as crossed out.
static func _style_color_picker(made: Theme, colors: Colors) -> void:
	var tabs: Dictionary[String, String] = {
		"tab_unselected": "normal", "tab_selected": "pressed", "tab_hovered": "hover", "tab_disabled": "disabled",
	}
	for tab: String in tabs:
		made.set_stylebox(tab, &"TabContainer", made.get_stylebox(tabs[tab], &"Button"))
	var ink: Color = colors.ink_on(colors.menu)
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		made.set_color(color_name, &"LinkButton", ink)
	made.set_constant(&"underline_spacing", &"LinkButton", 2)


## Long text (the manual) reads like a list: ink on the background colour, in the
## list's box. Links are in the accent colour, not underlined: an underline sits
## on the pixel font's baseline row and reads as crossed out.
static func _style_documents(made: Theme, colors: Colors) -> void:
	var ink: Color = colors.ink_on(colors.background)
	made.set_color(&"default_color", &"RichTextLabel", ink)
	made.set_color(&"selection_color", &"RichTextLabel", Color(colors.accent, 0.4))
	made.set_constant(&"line_separation", &"RichTextLabel", 2)
	var box: StyleBox = made.get_stylebox(&"panel", &"ItemList").duplicate()
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, 6.0)
	made.set_stylebox(&"normal", &"RichTextLabel", box)
	made.set_color(LINK_COLOR, &"RichTextLabel",
		colors.accent if contrast(colors.accent, colors.background) >= _READABLE else ink)


static func _exchange_colors(made: Theme, colors: Colors) -> void:
	for type: String in BASE.get_color_type_list():
		for color_name: String in BASE.get_color_list(type):
			made.set_color(color_name, type, _exchange(BASE.get_color(color_name, type), colors, colors.text))
	for type: String in _ON_BACKGROUND:
		for color_name: String in _ON_BACKGROUND[type]:
			made.set_color(color_name, type, colors.ink_on(colors.background))
	for type: String in _ON_ACCENT:
		for color_name: String in _ON_ACCENT[type]:
			made.set_color(color_name, type, colors.ink_on(colors.accent))
	made.set_color("font_placeholder_color", "LineEdit",
			colors.background.lerp(colors.ink_on(colors.background), 0.5))


static func _exchange_boxes(made: Theme, colors: Colors) -> void:
	# Some boxes are used more than once.
	var copies: Dictionary[StyleBox, StyleBox] = {}
	var raised: Dictionary[StyleBox, StyleBox] = {}
	for type: String in BASE.get_stylebox_type_list():
		for box_name: String in BASE.get_stylebox_list(type):
			var box: StyleBox = BASE.get_stylebox(box_name, type)
			if type not in _FLAT and _is_raised(box):
				if not raised.has(box):
					raised[box] = _raised(box as StyleBoxFlat, colors)
				made.set_stylebox(box_name, type, raised[box])
				continue
			if not copies.has(box):
				var copy: StyleBox = box.duplicate()
				var flat: StyleBoxFlat = copy as StyleBoxFlat
				if flat != null:
					flat.bg_color = _exchange(flat.bg_color, colors, colors.text)
					flat.border_color = _exchange(flat.border_color, colors, colors.text)
				var line: StyleBoxLine = copy as StyleBoxLine
				if line != null:
					line.color = _exchange(line.color, colors, colors.text)
				copies[box] = copy
			made.set_stylebox(box_name, type, copies[box])


## A box drawn raised (M3-L6): filled with the menu colour, with a 1-pixel outline
## in the text colour all round (buttons at rest, scroll bar grabbers).
static func _is_raised(box: StyleBox) -> bool:
	var flat: StyleBoxFlat = box as StyleBoxFlat
	if flat == null or not flat.draw_center or flat.bg_color.to_rgba32() != _BASE_COLORS[0].to_rgba32():
		return false
	if flat.border_color.to_rgba32() != _BASE_COLORS[1].to_rgba32():
		return false
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		if flat.get_border_width(side) != 1:
			return false
	return true


## The raised box as Deluxe Paint draws one: light top and left edges, dark
## right and bottom ones and two other corners (Colors.light_edge(), dark_edge()). A
## StyleBoxFlat has one border colour, so this is a picture stretched as nine
## parts (_RAISED_SIZE).
static func _raised(flat: StyleBoxFlat, colors: Colors) -> StyleBoxTexture:
	var dark: Color = colors.dark_edge()
	var light: Color = colors.light_edge()
	var last: int = _RAISED_SIZE - 1
	var picture: Image = Image.create_empty(_RAISED_SIZE, _RAISED_SIZE, false, Image.FORMAT_RGBA8)
	picture.fill(_exchange(flat.bg_color, colors, colors.text))
	for at: int in _RAISED_SIZE:
		picture.set_pixel(at, 0, light)
		picture.set_pixel(0, at, light)
		picture.set_pixel(last, at, dark)
		picture.set_pixel(at, last, dark)
	picture.set_pixel(last, 0, dark)
	picture.set_pixel(0, last, dark)
	var raised: StyleBoxTexture = StyleBoxTexture.new()
	raised.texture = ImageTexture.create_from_image(picture)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		raised.set_texture_margin(side, 1.0)
		raised.set_content_margin(side, flat.get_content_margin(side))
		raised.set_expand_margin(side, flat.get_expand_margin(side))
	return raised


static func _exchange_icons(made: Theme, colors: Colors) -> void:
	for type: String in BASE.get_icon_type_list():
		var ink: Color = colors.text
		if type == "FileDialog":
			ink = colors.ink_on(colors.background)
		elif type == "Window":
			ink = colors.ink_on(colors.accent)
		for icon_name: String in BASE.get_icon_list(type):
			made.set_icon(icon_name, type, _colored(BASE.get_icon(icon_name, type), colors, ink))


static func _colored(icon: Texture2D, colors: Colors, ink: Color) -> Texture2D:
	if not _pictures.has(icon):
		var original: Image = icon.get_image()
		original.convert(Image.FORMAT_RGBA8)
		_pictures[icon] = original
	var picture: Image = _pictures[icon].duplicate() as Image
	for y: int in picture.get_height():
		for x: int in picture.get_width():
			var color: Color = picture.get_pixel(x, y)
			# What cannot be seen still bleeds into the edges when the icon is scaled.
			var new_color: Color = ink
			if color.a > 0.0:
				new_color = _exchange(Color(color, 1.0), colors, ink)
			picture.set_pixel(x, y, Color(new_color, color.a))
	return ImageTexture.create_from_image(picture)


## The new colour for one of retro.tres. Colours with no role stay as they are.
static func _exchange(color: Color, colors: Colors, ink: Color) -> Color:
	var changes: Dictionary[int, Color] = {
		Color.BLACK.to_rgba32(): ink,
		_BASE_COLORS[1].to_rgba32(): ink,
		_BASE_COLORS[0].to_rgba32(): colors.menu,
		_BASE_COLORS[2].to_rgba32(): colors.background,
		_BASE_COLORS[3].to_rgba32(): colors.accent,
		_BASE_COLORS[4].to_rgba32(): colors.surround,
		_FADED.to_rgba32(): colors.faded(),
	}
	# Compared as whole numbers, because the file's colours are rounded.
	return changes.get(color.to_rgba32(), color)


static func _brightness(color: Color) -> float:
	var linear: Color = color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b
