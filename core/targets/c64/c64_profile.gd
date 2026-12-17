class_name C64Profile
extends TargetProfile
## The Commodore 64 (M7-10): mode "Hires Bitmap", 320×200 in 8×8 cells of two of
## the machine's 16 colours each (the screen RAM's two nibbles: foreground where
## the bitmap holds a 1, background where it holds a 0). Its colours are the
## built-in "C64 (Pepto)" palette, kept locked; documents may keep the "C64
## (Colodore)" measurement instead. Pixels are a little narrower than tall, as
## the canvas preset has them (PAL). Art Studio files (ArtStudioFormat).
## Multicolour (M7-11) and sprites (M7-12) come later.

const ID: StringName = &"c64"
const HIRES_SIZE: Vector2i = Vector2i(320, 200)
const PIXEL_ASPECT: float = 0.94
const CELL: Vector2i = Vector2i(8, 8)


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
	exporters.append(ArtStudioFormat.new())
