class_name ZxSpectrumProfile
extends TargetProfile
## The ZX Spectrum (M7-06): one mode, "Screen", 256×192 with 8×8 attribute cells
## of one ink and one paper colour and a shared BRIGHT bit (SpectrumCellRule), in
## the machine's 15 colours (the built-in "ZX Spectrum" palette, kept locked:
## entries 0-7 normal, 8-15 bright, bits G R B). FLASH comes in M7-07, its own
## attribute view in M7-08 and .scr files in M7-09.

const ID: StringName = &"zx_spectrum"
const SCREEN_SIZE: Vector2i = Vector2i(256, 192)


func _init() -> void:
	super(ID, "ZX Spectrum")
	var screen: TargetMode = TargetMode.new(&"screen", "Screen",
		[TargetScreen.new(&"screen", "Screen", SCREEN_SIZE, 1.0)] as Array[TargetScreen])
	screen.colors = 16
	screen.bit_depth = 8
	screen.fixed_palette = BuiltinPalettes.make(&"zx_spectrum")
	var cells: SpectrumCellRule = SpectrumCellRule.new()
	screen.rules.append(cells)
	screen.attribute_views.append(CellColorsView.of(cells))
	modes.append(screen)
