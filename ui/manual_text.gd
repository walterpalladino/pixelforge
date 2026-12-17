class_name ManualText
extends RefCounted
## The user manual (docs/MANUAL.md) for Help > PixelForge Manual (M6-16): split at
## its "## " headings into sections, each turned into RichTextLabel BBCode. Only
## the Markdown the manual uses is understood: headings, paragraphs, "- " and "1. "
## lists, tables, **bold**, *italics*, `code` and [links](#anchor). The same file
## ships beside the app and reads well as plain text.

const PATH: String = "res://docs/MANUAL.md"
## The first section: the title and what comes before the first "## " heading.
const FIRST_TITLE: String = "Introduction"


class Section:
	extends RefCounted
	var title: String = ""
	## As GitHub makes it from the heading: "files-import-and-export".
	var anchor: String = ""
	var bbcode: String = ""


## The manual's text, or "" when it cannot be read.
static func read() -> String:
	return FileAccess.get_file_as_string(PATH) if FileAccess.file_exists(PATH) else ""


## The sections of a manual. On a Mac (`mac`), "Ctrl+" reads "Cmd+".
static func sections(markdown: String, mac: bool) -> Array[Section]:
	var found: Array[Section] = []
	var current: Section = Section.new()
	current.title = FIRST_TITLE
	current.anchor = anchor_of(FIRST_TITLE)
	var lines: PackedStringArray = []
	for line: String in markdown.split("\n"):
		if line.begins_with("## "):
			current.bbcode = _blocks(lines, mac)
			found.append(current)
			current = Section.new()
			current.title = line.substr(3).strip_edges()
			current.anchor = anchor_of(current.title)
			lines = []
		else:
			lines.append(line.trim_suffix("\r"))
	current.bbcode = _blocks(lines, mac)
	found.append(current)
	return found


## GitHub's anchor for a heading: lower case, spaces to "-", other punctuation gone.
static func anchor_of(title: String) -> String:
	var kept: String = ""
	for character: String in title.to_lower():
		if character == " ":
			kept += "-"
		elif character == "-" or character == "_" or (character >= "a" and character <= "z") \
				or (character >= "0" and character <= "9"):
			kept += character
	return kept


## One line of Markdown text as BBCode.
static func inline(text: String, mac: bool = false) -> String:
	if mac:
		text = text.replace("Ctrl+", "Cmd+")
	var link: RegEx = RegEx.create_from_string("\\[([^\\]]+)\\]\\(([^)]+)\\)")
	var made: String = ""
	var at: int = 0
	for found: RegExMatch in link.search_all(text):
		made += _styled(_escaped(text.substr(at, found.get_start() - at)))
		made += "[url=%s]%s[/url]" % [found.get_string(2), _styled(_escaped(found.get_string(1)))]
		at = found.get_end()
	return made + _styled(_escaped(text.substr(at)))


static func _escaped(text: String) -> String:
	return text.replace("[", "[lb]")


static func _styled(text: String) -> String:
	text = RegEx.create_from_string("\\*\\*(.+?)\\*\\*").sub(text, "[b]$1[/b]", true)
	text = RegEx.create_from_string("(?<![\\w*])\\*(?!\\s)(.+?)(?<!\\s)\\*(?![\\w*])").sub(text, "[i]$1[/i]", true)
	text = RegEx.create_from_string("`([^`]+)`").sub(text, "[code]$1[/code]", true)
	return text


static func _blocks(lines: PackedStringArray, mac: bool) -> String:
	var parts: PackedStringArray = []
	var paragraph: PackedStringArray = []
	var table: Array[PackedStringArray] = []
	var numbered: RegEx = RegEx.create_from_string("^(\\d+)\\. (.*)$")
	for line: String in lines + PackedStringArray([""]):
		var is_row: bool = line.begins_with("|")
		if not table.is_empty() and not is_row:
			parts.append(_table(table, mac))
			table = []
		if line.strip_edges().is_empty() or line.begins_with("# ") or line.begins_with("### ") or is_row \
				or line.begins_with("- ") or numbered.search(line) != null:
			if not paragraph.is_empty():
				parts.append(inline(" ".join(paragraph), mac))
				paragraph = []
		if line.strip_edges().is_empty():
			continue
		if line.begins_with("# "):
			parts.append("[font_size=16]%s[/font_size]" % inline(line.substr(2), mac))
		elif line.begins_with("### "):
			parts.append("[b]%s[/b]" % inline(line.substr(4), mac))
		elif is_row:
			table.append(_cells(line))
		elif line.begins_with("- "):
			parts.append("[indent]- %s[/indent]" % inline(line.substr(2), mac))
		elif numbered.search(line) != null:
			var item: RegExMatch = numbered.search(line)
			parts.append("[indent]%s. %s[/indent]" % [item.get_string(1), inline(item.get_string(2), mac)])
		else:
			paragraph.append(line.strip_edges())
	return "\n\n".join(parts)


static func _cells(row: String) -> PackedStringArray:
	var cells: PackedStringArray = []
	for cell: String in row.strip_edges().trim_prefix("|").trim_suffix("|").split("|"):
		cells.append(cell.strip_edges())
	return cells


## A Markdown table: the first row is the heading, the "---" row is left out.
static func _table(rows: Array[PackedStringArray], mac: bool) -> String:
	var columns: int = rows[0].size()
	var made: String = "[table=%d]" % columns
	for row: int in rows.size():
		var cells: PackedStringArray = rows[row]
		if row == 1 and cells.size() > 0 and cells[0].begins_with("---"):
			continue
		for column: int in columns:
			var text: String = inline(cells[column] if column < cells.size() else "", mac)
			if row == 0:
				text = "[b]%s[/b]" % text
			made += "[cell padding=0,1,10,3]%s[/cell]" % text
	return made + "[/table]"
