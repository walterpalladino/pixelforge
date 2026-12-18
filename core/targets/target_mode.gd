class_name TargetMode
extends RefCounted
## One screen mode of a target: its screen sizes, the colours it can show and the
## rules its pictures follow. For example ZX Spectrum "Screen", C64 "Multicolour
## bitmap", Amiga "LowRes" (with PAL and NTSC screens).
##
## Colours: `colors` palette entries at most, each with `bit_depth` bits per
## channel. A machine with colours of its own (ZX Spectrum, C64) gives them as
## `fixed_palette`, which documents keep locked. A machine that makes some entries
## from others (Amiga Extra Half-Brite) overrides derive().

var id: StringName
## As the New dialog shows it ("LowRes").
var name: String
## The first is the default.
var screens: Array[TargetScreen] = []
## How many palette entries pictures may use (2–256).
var colors: int = Palette.MAX_SIZE
## Bits per channel of the machine's colours (one of Palette.BIT_DEPTHS).
var bit_depth: int = Palette.DEFAULT_BIT_DEPTH
## The machine's own colours when they cannot be changed; null when the palette
## is free.
var fixed_palette: Palette = null
## Other measurements of the same fixed colours that documents may keep instead
## (the C64: Colodore beside Pepto). Same size and order as `fixed_palette`.
var other_palettes: Array[Palette] = []
## The palette a new document starts with when the palette is free (fitted to
## the mode); null for `colors` greys.
var start_palette: Palette = null
var rules: Array[TargetRule] = []
## The cells the machine keeps attributes for besides the pixels (M7-07, M7-08:
## the ZX Spectrum's 8×8 ink, paper, BRIGHT and FLASH), stored in the document as
## TargetCells; Vector2i.ZERO when the mode keeps none.
var attribute_cell: Vector2i = Vector2i.ZERO
## How many colours each attribute cell keeps in order (the Spectrum: ink, paper).
var kept_colors: int = 0
## Whether attribute cells can flash (M7-07: the Spectrum's FLASH swaps ink and
## paper), and how long each half lasts, in seconds (16 frames at 50 Hz).
var flash: bool = false
var flash_seconds: float = 0.32
## The ways the editor can show the picture as the machine stores it (M7-05),
## the first being the usual one. Empty when the mode has none.
var attribute_views: Array[AttributeView] = []


func _init(mode_id: StringName, mode_name: String, mode_screens: Array[TargetScreen]) -> void:
	id = mode_id
	name = mode_name
	screens = mode_screens


## The screen with this id, or null.
func get_screen(screen_id: StringName) -> TargetScreen:
	for screen: TargetScreen in screens:
		if screen.id == screen_id:
			return screen
	return null


## The palette a new document in this mode starts with: the machine's own colours,
## `start_palette`, or greys (16 at most).
func starting_palette() -> Palette:
	if fixed_palette != null:
		return fitted_palette(fixed_palette)
	if start_palette != null:
		return fitted_palette(start_palette)
	var greys: Palette = Palette.grayscale(mini(colors, 16))
	return fitted_palette(greys)


## The palette converting the full-colour picture `rgb` to this mode uses, when the
## document has `palette`: the machine's own colours for a fixed palette; for a
## free one, `palette` fitted when it has no more entries than the mode shows
## (the user's colours, at the mode's bit depth), else `colors` new ones chosen
## for the picture (Quantizer), fitted.
func palette_for(rgb: Image, palette: Palette) -> Palette:
	if fixed_palette != null or palette.size() <= colors:
		return fitted_palette(palette)
	# Only the entries the machine does not make from others are chosen.
	var chosen: Palette = palette.clone()
	chosen.set_colors(Quantizer.palette_for(rgb, free_colors()))
	return fitted_palette(chosen)


## `palette` changed as little as possible to suit the mode: the machine's own
## colours (locked) for a fixed palette; otherwise the mode's bit depth, no more
## entries than the mode has, and the derived entries made. A new palette.
func fitted_palette(palette: Palette) -> Palette:
	if fixed_palette != null:
		var own: Palette = fixed_palette.clone()
		for other: Palette in other_palettes:
			if palette.get_colors() == other.get_colors():
				own = other.clone()
		own.locked = true
		return own
	var fitted: Palette = palette.clone()
	fitted.locked = false
	fitted.bit_depth = bit_depth
	var kept: PackedColorArray = palette.get_colors().slice(0, colors)
	fitted.set_colors(derive(kept))
	return fitted


## What in `palette` does not suit the mode, for the user; empty when it suits.
func palette_problems(palette: Palette) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if fixed_palette != null:
		var own: bool = palette.get_colors() == fixed_palette.get_colors()
		for other: Palette in other_palettes:
			own = own or palette.get_colors() == other.get_colors()
		if not own:
			problems.append("The palette is not the machine's own %d colours." % fixed_palette.size())
		return problems
	if palette.size() > colors:
		problems.append("The palette has %d entries; %s shows %d." % [palette.size(), name, colors])
	for at: int in palette.size():
		if Palette.snap(palette.get_color(at), bit_depth) != palette.get_color(at):
			problems.append("Some colours need more than %d bits per channel." % bit_depth)
			break
	var kept: PackedColorArray = palette.get_colors().slice(0, colors)
	if derive(kept) != kept:
		problems.append("Entries the machine makes from others do not match them.")
	return problems


## The entry the machine makes entry `index` from (Extra Half-Brite: 40 from 8),
## or -1 when `index` is free. Modes overriding derive() override this too.
func derived_from(_index: int) -> int:
	return -1


## How many of the `colors` entries are free (not made from others).
func free_colors() -> int:
	var count: int = 0
	for index: int in colors:
		if derived_from(index) < 0:
			count += 1
	return count


## `order` (PaletteOps: order[new] = old) with the entries made from others
## following their sources (if entry 3 moves to 7, 35 moves to 39). Empty when
## `order` moves a made entry itself, or a free one onto a made one's place.
func follow_order(order: PackedInt32Array) -> PackedInt32Array:
	var made_of: Dictionary[int, int] = {}
	for at: int in order.size():
		var source: int = derived_from(at)
		if source >= 0:
			made_of[source] = at
		if (source >= 0 or derived_from(order[at]) >= 0) and order[at] != at:
			return PackedInt32Array()
	var followed: PackedInt32Array = order.duplicate()
	for at: int in order.size():
		var source: int = derived_from(at)
		if source >= 0 and source < order.size() and made_of.has(order[source]):
			followed[at] = made_of[order[source]]
	return followed


## The colours with the entries the machine makes from others set. `colors_in`
## holds at most `colors` entries; a mode may add the entries it makes (Extra
## Half-Brite makes 32-63 even from 32 colours). The default makes none. Work at the mode's
## bit depth, as the hardware does (Extra Half-Brite halves the 4-bit value):
## the palette rounds every colour to that depth afterwards.
func derive(colors_in: PackedColorArray) -> PackedColorArray:
	return colors_in


## Converts a full-colour picture (RGBA8, see TargetConvert) to this mode: each
## pixel mapped to `palette`'s first `colors` entries (dithered as `dithering`
## says), then each rule picks its places' colours from the RGB
## (TargetRule.convert(); cells choose the best colours together and dither within
## them), then the rules fix what is still broken. `palette` is the mode's
## (fitted_palette()); `background` the index clear pixels will show. RG8, every
## pixel opaque.
func convert(rgb: Image, palette: Palette, background: int,
		dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE) -> Image:
	var all: PackedColorArray = palette.get_colors()
	var usable: int = mini(all.size(), colors)
	var picture: Image = ColorMapper.new(all, usable).map(rgb, dithering)
	for rule: TargetRule in rules:
		rule.convert(rgb, all, usable, background, picture, dithering)
	var whole: Rect2i = Rect2i(Vector2i.ZERO, picture.get_size())
	for _turn: int in TargetCheck.FIX_ROUNDS:
		var changed: int = 0
		for rule: TargetRule in rules:
			changed += rule.fix(picture, all, background, rule.places(whole, picture.get_size()))
		if changed == 0:
			break
	return picture
