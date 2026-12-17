class_name ZxSpectrumProfile
extends TargetProfile
## The ZX Spectrum (M7-06): one mode, "Screen", 256×192 with 8×8 attribute cells
## of one ink and one paper colour and a shared BRIGHT bit (SpectrumCellRule), in
## the machine's 15 colours (the built-in "ZX Spectrum" palette, kept locked:
## entries 0-7 normal, 8-15 bright, bits G R B). FLASH (M7-07) swaps a cell's
## colours every 16 frames. Its attribute view, Ink & Paper, came in M7-08, and
## .scr screen files (ScrFormat) in M7-09.

const ID: StringName = &"zx_spectrum"
const SCREEN_SIZE: Vector2i = Vector2i(256, 192)
## FLASH swaps ink and paper every 16 frames of the 50 Hz picture.
const FLASH_FRAMES: float = 16.0
const FRAME_RATE: float = 50.0


func _init() -> void:
	super(ID, "ZX Spectrum")
	var screen: TargetMode = TargetMode.new(&"screen", "Screen",
		[TargetScreen.new(&"screen", "Screen", SCREEN_SIZE, 1.0)] as Array[TargetScreen])
	screen.colors = 16
	screen.bit_depth = 8
	screen.fixed_palette = BuiltinPalettes.make(&"zx_spectrum")
	var cells: SpectrumCellRule = SpectrumCellRule.new()
	screen.rules.append(cells)
	screen.attribute_views.append(SpectrumAttributeView.new(cells.cell))
	screen.attribute_views.append(CellColorsView.of(cells))
	screen.attribute_cell = cells.cell
	screen.kept_colors = 2
	screen.flash = true
	screen.flash_seconds = FLASH_FRAMES / FRAME_RATE
	modes.append(screen)
	exporters.append(ScrFormat.new())
