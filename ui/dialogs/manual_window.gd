class_name ManualWindow
extends AcceptDialog
## Help > PixelForge Manual (M6-16): docs/MANUAL.md inside the app, its sections
## listed on the left and the chosen one on the right. Links to other sections
## open them; links to the web open in the browser.

const NAV_WIDTH: float = 176.0
const PAGE_SIZE: Vector2 = Vector2(384.0, 270.0)

var _nav: ItemList = ItemList.new()
var _page: RichTextLabel = RichTextLabel.new()
var _sections: Array[ManualText.Section] = []


func _init() -> void:
	title = "PixelForge Manual"
	ok_button_text = "Close"
	var sides: HBoxContainer = HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	add_child(sides)
	_nav.name = "Sections"
	_nav.custom_minimum_size = Vector2(NAV_WIDTH, PAGE_SIZE.y)
	_nav.item_selected.connect(show_section)
	sides.add_child(_nav)
	_page.name = "Page"
	_page.bbcode_enabled = true
	_page.custom_minimum_size = PAGE_SIZE
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.selection_enabled = true
	_page.meta_underlined = false
	# The meta of a [url] is its text.
	_page.meta_clicked.connect(follow)
	sides.add_child(_page)
	load_manual(ManualText.read())


## Shows a manual (the text of docs/MANUAL.md).
func load_manual(markdown: String) -> void:
	_sections = ManualText.sections(markdown, OS.has_feature("macos"))
	_nav.clear()
	for section: ManualText.Section in _sections:
		_nav.add_item(section.title)
	if markdown.is_empty():
		_page.text = "The manual could not be found. It is MANUAL.md, beside the app."
	else:
		show_section(0)


func section_titles() -> PackedStringArray:
	var titles: PackedStringArray = []
	for section: ManualText.Section in _sections:
		titles.append(section.title)
	return titles


func show_section(at: int) -> void:
	if at < 0 or at >= _sections.size():
		return
	_nav.select(at)
	_nav.ensure_current_is_visible()
	_page.text = _linked(_sections[at].bbcode)
	_page.scroll_to_line(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and not _sections.is_empty() and is_node_ready():
		show_section(maxi(0, _sections.find_custom(func(section: ManualText.Section) -> bool:
			return section.title == get_section())))


## Links in the theme's link colour.
func _linked(bbcode: String) -> String:
	var color: String = _page.get_theme_color(AppTheme.LINK_COLOR, &"RichTextLabel").to_html(false)
	return bbcode.replace("[url=", "[color=#%s][url=" % color).replace("[/url]", "[/url][/color]")


## The section shown, by title.
func get_section() -> String:
	var chosen: PackedInt32Array = _nav.get_selected_items()
	return _sections[chosen[0]].title if not chosen.is_empty() else ""


## Shows the section a manual link names ("#colour-cycling"); other links open
## in the browser.
func follow(link: String) -> void:
	if not link.begins_with("#"):
		OS.shell_open(link)
		return
	for at: int in _sections.size():
		if _sections[at].anchor == link.substr(1):
			show_section(at)
			return
