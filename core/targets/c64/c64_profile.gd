class_name C64Profile
extends TargetProfile
## The Commodore 64. Its colours are the built-in "C64 (Pepto)" palette, kept
## locked; documents may keep the "C64 (Colodore)" measurement instead. Pixel
## aspects are the canvas presets' (PAL).
## - "Hires Bitmap" (M7-10): 320×200 in 8×8 cells of two of the 16 colours each
##   (the screen RAM's two nibbles: foreground where the bitmap holds a 1,
##   background where it holds a 0). Art Studio files (ArtStudioFormat).
## - "Multicolour Bitmap" (M7-11): 160×200 double-wide pixels in 4×8 cells of
##   three free colours each (screen RAM high and low nibbles, colour RAM) beside
##   one background colour for the whole picture ($D021: the document's background
##   colour). Koala Painter files (KoalaFormat).
## Sprites (M7-12) come later.

const ID: StringName = &"c64"
const HIRES_SIZE: Vector2i = Vector2i(320, 200)
const PIXEL_ASPECT: float = 0.94
const CELL: Vector2i = Vector2i(8, 8)
const MULTICOLOR_SIZE: Vector2i = Vector2i(160, 200)
const MULTICOLOR_ASPECT: float = 1.87
const MULTICOLOR_CELL: Vector2i = Vector2i(4, 8)


func _init() -> void:
	super(ID, "C64")
	var hires: TargetMode = TargetMode.new(&"hires", "Hires Bitmap",
		[TargetScreen.new(&"screen", "Screen", HIRES_SIZE, PIXEL_ASPECT)] as Array[TargetScreen])
	hires.colors = 16
	hires.bit_depth = 8
	hires.fixed_palette = BuiltinPalettes.make(&"c64_pepto")
	hires.other_palettes.append(BuiltinPalettes.make(&"c64_colodore"))
	var cells: CellColorsRule = CellColorsRule.new(CELL, 2, false, "Foreground and background")
	hires.rules.append(cells)
	hires.attribute_cell = CELL
	hires.kept_colors = 2
	hires.attribute_views.append(CellPairView.new(&"screen_ram", "Screen RAM", CELL, "Foreground", "Background"))
	hires.attribute_views.append(CellColorsView.of(cells))
	modes.append(hires)
	var multicolor: TargetMode = TargetMode.new(&"multicolor", "Multicolour Bitmap",
		[TargetScreen.new(&"screen", "Screen", MULTICOLOR_SIZE, MULTICOLOR_ASPECT)] as Array[TargetScreen])
	multicolor.colors = 16
	multicolor.bit_depth = 8
	multicolor.fixed_palette = hires.fixed_palette
	multicolor.other_palettes = hires.other_palettes
	var slots: CellColorsRule = CellColorsRule.new(MULTICOLOR_CELL, 3, true, "Three colours and the background")
	multicolor.rules.append(slots)
	multicolor.attribute_cell = MULTICOLOR_CELL
	multicolor.kept_colors = 3
	multicolor.attribute_views.append(CellSlotsView.new(&"screen_colour_ram", "Screen & Colour RAM", MULTICOLOR_CELL,
		PackedStringArray(["Screen hi", "Screen lo", "Colour RAM"])))
	multicolor.attribute_views.append(CellColorsView.of(slots))
	modes.append(multicolor)
	exporters.append(ArtStudioFormat.new())
	exporters.append(KoalaFormat.new())
