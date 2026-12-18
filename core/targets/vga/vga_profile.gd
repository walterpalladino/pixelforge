class_name VgaProfile
extends TargetProfile
## The IBM PC's VGA (M7-22 to M7-24), on the "PC" platform. No attribute cells: a
## mode's limits are its number of colours and the DAC's 6 bits per channel (64
## levels, 262,144 colours). The palette is free; the BIOS default is only where
## new documents start.
## The 256-colour modes show the most a palette holds, so no rule limits their
## pixels: a picture with a fitting palette suits the mode, and converting a
## full-colour picture is mapping (and dithering) to the palette. They start
## from the built-in "VGA mode 13h default" (6-bit).
## - "Mode 13h" (MCGA/VGA, BIOS): 320×200, one byte per pixel, 70 Hz.
## - The tweaked modes, set by programming the VGA's registers directly, the
##   memory "unchained" into 4 planes (Michael Abrash, Dr. Dobb's Journal 1991,
##   and his Graphics Programming Black Book, chapters 47-49):
##   - "Mode X": 320×240, 13h's 320 pixels on the 480-line (60 Hz) timing of the
##     640×480 modes, each line shown twice: square pixels.
##   - "Tweaked 400": 320×400, 13h without its lines shown twice (400 lines, 70 Hz).
##   - "Tweaked 360": 360×480, the 28.322 MHz clock of 720-wide text spread over
##     the same width (360 pixels where 640×480 has 640), 480 lines at 60 Hz.
## - "Mode 12h" (VGA, BIOS): 640×480 in 16 colours, 4 planes, 60 Hz. On the
##   hardware a pixel's 4 bits pick one of 16 attribute registers, which point
##   into the DAC: for a picture that is 16 free colours at 6 bits. New documents
##   start from the BIOS's 16 (the built-in "EGA default"). An IndexLimitRule (no
##   entry past 15) gives the clash overlay, strict mode and Fix Clashes.
## Every one fills a 4:3 display, so a pixel's aspect (width over height) is
## (4 / width) ÷ (3 / height): 0.83, 1.0, 1.67, 1.78 and 1.0.
##
## Later (TODO): native files (M7-25: Deluxe Paint IIe PBM, raw dumps, PCX).

const ID: StringName = &"vga"
const PLATFORM: String = "PC"
## The DAC's bits per channel.
const BIT_DEPTH: int = 6
const MODE_13H: StringName = &"13h"
const MODE_X: StringName = &"mode_x"
const TWEAKED_400: StringName = &"tweaked_400"
const TWEAKED_360: StringName = &"tweaked_360"
const MODE_12H: StringName = &"12h"
## Every mode has one screen, of this id.
const SCREEN: StringName = &"screen"
const SIZE_13H: Vector2i = Vector2i(320, 200)


func _init() -> void:
	super(ID, "PC VGA", PLATFORM)
	modes.append(make_mode(MODE_13H, "Mode 13h", SIZE_13H))
	modes.append(make_mode(MODE_X, "Mode X", Vector2i(320, 240)))
	modes.append(make_mode(TWEAKED_400, "Tweaked 400", Vector2i(320, 400)))
	modes.append(make_mode(TWEAKED_360, "Tweaked 360", Vector2i(360, 480)))
	var mode_12h: TargetMode = make_mode(MODE_12H, "Mode 12h", Vector2i(640, 480), 16, &"ega")
	mode_12h.rules.append(IndexLimitRule.new(mode_12h.colors, "16 colours (4 planes)"))
	modes.append(mode_12h)


## The pixel aspect of `size` filling a 4:3 display, to two places as the canvas
## presets give it (320×200: 0.83).
static func aspect_of(size: Vector2i) -> float:
	return snappedf((4.0 / float(size.x)) / (3.0 / float(size.y)), 0.01)


## A mode of `colors` colours at 6 bits, one screen of `size`, new documents
## starting from the built-in palette `start` (fitted: unlocked, `colors` at most).
static func make_mode(mode_id: StringName, mode_name: String, size: Vector2i, colors: int = Palette.MAX_SIZE,
		start: StringName = &"vga_mode13h") -> TargetMode:
	var screens: Array[TargetScreen] = [TargetScreen.new(SCREEN, "Screen", size, aspect_of(size))]
	var mode: TargetMode = TargetMode.new(mode_id, mode_name, screens)
	mode.colors = colors
	mode.bit_depth = BIT_DEPTH
	mode.start_palette = BuiltinPalettes.make(start)
	return mode
