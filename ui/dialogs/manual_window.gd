class_name ManualWindow
extends SectionWindow
## Help > PixelForge Manual (M6-16): docs/MANUAL.md inside the app, one section
## (one "## " heading) at a time.


func _init() -> void:
	# First: the base makes the list and the page.
	super()
	title = "PixelForge Manual"
	load_manual(ManualText.read())


## Shows a manual (the text of docs/MANUAL.md).
func load_manual(markdown: String) -> void:
	clear_sections()
	if markdown.is_empty():
		show_message("The manual could not be found. It is MANUAL.md, beside the app.")
		return
	for section: ManualText.Section in ManualText.sections(markdown, OS.has_feature("macos")):
		add_section(section.title, section.anchor, func() -> String: return section.bbcode)
	show_section(0)
