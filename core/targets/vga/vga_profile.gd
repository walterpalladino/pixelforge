class_name VgaProfile
extends TargetProfile
## The IBM PC's VGA (M7-22), on the "PC" platform. No attribute cells: a mode's
## limits are its number of colours and the DAC's 6 bits per channel (64 levels,
## 262,144 colours). The palette is free; the BIOS default (the built-in "VGA mode
## 13h default", 6-bit) is only where new documents start.
## - "Mode 13h" (MCGA/VGA): 320×200, 256 colours, one byte per pixel. Its pixels
##   are taller than wide on a 4:3 display: (4 / 320) ÷ (3 / 200) = 0.83, as the
##   canvas preset has it. 256 entries is the most a palette holds, so no rule
##   limits the pixels: every picture with a fitting palette suits the mode.
##   Converting a full-colour picture is mapping (and dithering) to the palette.
##
## Later (TODO): the tweaked 256-colour modes (M7-23), mode 12h in 16 colours
## (M7-24) and native files (M7-25: Deluxe Paint IIe PBM, raw dumps).

const ID: StringName = &"vga"
const PLATFORM: String = "PC"
## The DAC's bits per channel.
const BIT_DEPTH: int = 6
const MODE_13H: StringName = &"13h"
const SCREEN: StringName = &"screen"
const SIZE_13H: Vector2i = Vector2i(320, 200)
## Width over height of a 13h pixel on a 4:3 display.
const ASPECT_13H: float = 0.83


func _init() -> void:
	super(ID, "PC VGA", PLATFORM)
	var screens: Array[TargetScreen] = [TargetScreen.new(SCREEN, "Screen", SIZE_13H, ASPECT_13H)]
	var mode_13h: TargetMode = TargetMode.new(MODE_13H, "Mode 13h", screens)
	mode_13h.colors = Palette.MAX_SIZE
	mode_13h.bit_depth = BIT_DEPTH
	mode_13h.start_palette = BuiltinPalettes.make(&"vga_mode13h")
	modes.append(mode_13h)
