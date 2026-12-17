class_name SectionWindow
extends AcceptDialog
## A window of long text in sections, listed on the left like the pages of
## Preferences, with the chosen one on the right: the manual (M6-16) and the
## licences (M6-17). A section's text is BBCode, made the first time it is shown.
## Links to "#anchor" open that section; other links open in the browser.

const NAV_WIDTH: float = 176.0
const PAGE_SIZE: Vector2 = Vector2(384.0, 270.0)

# Made in _init. Subclasses call super() first in their _init: Godot does not
# run this one before theirs.
var _nav: ItemList
var _page: RichTextLabel
var _titles: PackedStringArray = []
var _anchors: PackedStringArray = []
## Each makes its section's BBCode.
var _makers: Array[Callable] = []
var _made: Dictionary[int, String] = {}


func _init() -> void:
	ok_button_text = "Close"
	var sides: HBoxContainer = HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	add_child(sides)
	_nav = ItemList.new()
	_nav.name = "Sections"
	_nav.custom_minimum_size = Vector2(NAV_WIDTH, PAGE_SIZE.y)
	_nav.item_selected.connect(show_section)
	sides.add_child(_nav)
	_page = RichTextLabel.new()
	_page.name = "Page"
	_page.bbcode_enabled = true
	_page.custom_minimum_size = PAGE_SIZE
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.selection_enabled = true
	_page.meta_underlined = false
	# The meta of a [url] is its text.
	_page.meta_clicked.connect(follow)
	sides.add_child(_page)


func clear_sections() -> void:
	_titles.clear()
	_anchors.clear()
	_makers.clear()
	_made.clear()
	_nav.clear()
	_page.text = ""


## `make` returns the section's BBCode.
func add_section(title_text: String, anchor: String, make: Callable) -> void:
	_titles.append(title_text)
	_anchors.append(anchor)
	_makers.append(make)
	_nav.add_item(title_text)


## Shown when there are no sections.
func show_message(text: String) -> void:
	_page.text = escaped(text)


func section_titles() -> PackedStringArray:
	return _titles.duplicate()


func show_section(at: int) -> void:
	if at < 0 or at >= _titles.size():
		return
	if not _made.has(at):
		_made[at] = str(_makers[at].call())
	_nav.select(at)
	_nav.ensure_current_is_visible()
	_page.text = _linked(_made[at])
	_page.scroll_to_line(0)


## The section shown, by title.
func get_section() -> String:
	var chosen: PackedInt32Array = _nav.get_selected_items()
	return _titles[chosen[0]] if not chosen.is_empty() else ""


## The text shown now, without its BBCode.
func get_page_text() -> String:
	return _page.get_parsed_text()


## Shows the section a link names ("#colour-cycling"); other links open in the
## browser.
func follow(link: String) -> void:
	if not link.begins_with("#"):
		OS.shell_open(link)
		return
	var at: int = _anchors.find(link.substr(1))
	if at >= 0:
		show_section(at)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and not _titles.is_empty() and is_node_ready():
		show_section(maxi(0, _titles.find(get_section())))


## Plain text as BBCode: its square brackets stay text.
static func escaped(text: String) -> String:
	return text.replace("[", "[lb]")


## Links in the theme's link colour.
func _linked(bbcode: String) -> String:
	var color: String = _page.get_theme_color(AppTheme.LINK_COLOR, &"RichTextLabel").to_html(false)
	return bbcode.replace("[url=", "[color=#%s][url=" % color).replace("[/url]", "[/url][/color]")
