class_name TargetCheck
extends RefCounted
## Checks a document against its target: the rules over the picture (the places
## that break them, for the clash overlay, strict mode and auto-fix of M7-02..04),
## and the size and palettes (for the user, when the document opens or the target
## changes).

## How many times auto-fix goes round the rules at most.
const FIX_ROUNDS: int = 4


## The picture rules check: the visible pixel layers stacked bottom first, as
## stored (cycling off). RG8: index and coverage.
static func picture_of(document: Document) -> Image:
	var shown: Array[Image] = []
	for layer: Layer in document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			shown.append(layer.get_image())
	if shown.is_empty():
		return Image.create_empty(document.size.x, document.size.y, false, IndexImage.FORMAT)
	return Composite.flatten(shown)


## What `mode` keeps per attribute cell for `document` (TargetCells, a copy): the
## document's own when they are cells of this mode, else none kept yet; null when
## the mode keeps no attributes.
static func cells_of(document: Document, mode: TargetMode) -> TargetCells:
	if mode == null or mode.attribute_cell == Vector2i.ZERO:
		return null
	var kept: TargetCells = document.target_cells
	var made: TargetCells = TargetCells.make(document.size, mode.attribute_cell, mode.kept_colors)
	if kept == null or kept.cell != mode.attribute_cell or not kept.fits(document.size):
		return made
	if kept.per_cell == mode.kept_colors:
		return kept
	# Cells saved keeping other colours (format 5 kept flags only): the flags stay.
	return TargetCells.of(document.size, made.cell, kept.flags, made.colors)


## The places in `area` (the whole picture when empty) that break the mode's
## rules, rule by rule.
static func clashes(document: Document, mode: TargetMode, area: Rect2i = Rect2i()) -> Array[TargetClash]:
	var whole: Rect2i = Rect2i(Vector2i.ZERO, document.size)
	var checked: Rect2i = whole if area.size == Vector2i.ZERO else area.intersection(whole)
	var found: Array[TargetClash] = []
	if checked.size == Vector2i.ZERO:
		return found
	var picture: Image = picture_of(document)
	for rule: TargetRule in mode.rules:
		found.append_array(rule.check(picture, document.background_index, rule.places(checked, document.size),
			document.get_palette().get_colors()))
	return found


## Auto-fix (M7-04): the picture as exported (see picture_of()) with the places
## around `area` (the whole picture when empty) fixed, rule by rule. Fixing for
## one rule can break another (a cell may get an entry past the palette limit
## back), so the rules go round again while they change anything, a few times
## at most. Places a rule cannot fix are left.
static func fixed_picture(document: Document, mode: TargetMode, area: Rect2i = Rect2i()) -> Image:
	var picture: Image = picture_of(document)
	var whole: Rect2i = Rect2i(Vector2i.ZERO, document.size)
	var checked: Rect2i = whole if area.size == Vector2i.ZERO else area.intersection(whole)
	if checked.size == Vector2i.ZERO:
		return picture
	var colors: PackedColorArray = document.get_palette().get_colors()
	for _turn: int in FIX_ROUNDS:
		var changed: int = 0
		for rule: TargetRule in mode.rules:
			changed += rule.fix(picture, colors, document.background_index, rule.places(checked, document.size))
		if changed == 0:
			break
	return picture


## What about the document does not suit its target, for the user: an unknown
## profile, mode or screen, another size, palettes the mode cannot show. Empty
## when it suits (or has no target). Pixels breaking rules are clashes(), not here.
static func problems(document: Document) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if not document.has_target():
		return found
	var choice: TargetProfiles.Choice = TargetProfiles.choice_of(document)
	if choice == null:
		found.append("This document was made for a target this version of PixelForge does not know (%s). " \
			% target_text(document) + "Its limits are not checked.")
		return found
	if document.size != choice.screen.size:
		found.append("The canvas is %d×%d; %s is %d×%d." % [document.size.x, document.size.y,
			choice.describe(), choice.screen.size.x, choice.screen.size.y])
	for at: int in document.palette_count():
		var palette: Palette = document.get_palette_at(at)
		for problem: String in choice.mode.palette_problems(palette):
			found.append(problem if document.palette_count() == 1 else "%s: %s" % [palette.name, problem])
	return found


## The ids the document keeps, "profile / mode / screen".
static func target_text(document: Document) -> String:
	return "%s / %s / %s" % [document.target_profile, document.target_mode, document.target_screen]
