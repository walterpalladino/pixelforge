class_name VgaProfile
extends TargetProfile
## The IBM PC's VGA (M7-22, M7-23), on the "PC" platform. No attribute cells: a
## mode's limits are its number of colours and the DAC's 6 bits per channel (64
## levels, 262,144 colours). The palette is free; the BIOS default (the built-in
## "VGA mode 13h default", 6-bit) is only where new documents start.
## Every mode here shows 256 colours, the most a palette holds, so no rule limits
## the pixels: a picture with a fitting palette suits the mode, and converting a
## full-colour picture is mapping (and dithering) to the palette.
## - "Mode 13h" (MCGA/VGA, BIOS): 320×200, one byte per pixel, 70 Hz.
## - The tweaked modes, set by programming the VGA's registers directly, the
##   memory "unchained" into 4 planes (Michael Abrash, Dr. Dobb's Journal 1991,
##   and his Graphics Programming Black Book, chapters 47-49):
##   - "Mode X": 320×240, 13h's 320 pixels on the 480-line (60 Hz) timing of the
##     640×480 modes, each line shown twice: square pixels.
##   - "Tweaked 400": 320×400, 13h without its lines shown twice (400 lines, 70 Hz).
##   - "Tweaked 360": 360×480, the 28.322 MHz clock of 720-wide text spread over
##     the same width (360 pixels where 640×480 has 640), 480 lines at 60 Hz.
## Every one fills a 4:3 display, so a pixel's aspect (width over height) is
## (4 / width) ÷ (3 / height): 0.83, 1.0, 1.67 and 1.78.
##
## Later (TODO): mode 12h in 16 colours (M7-24) and native files (M7-25: Deluxe
## Paint IIe PBM, raw dumps).

const ID: StringName = &"vga"
const PLATFORM: String = "PC"
## The DAC's bits per channel.
const BIT_DEPTH: int = 6
const MODE_13H: StringName = &"13h"
const MODE_X: StringName = &"mode_x"
const TWEAKED_400: StringName = &"tweaked_400"
const TWEAKED_360: StringName = &"tweaked_360"
## Every mode has one screen, of this id.
const SCREEN: StringName = &"screen"
const SIZE_13H: Vector2i = Vector2i(320, 200)


func _init() -> void:
	super(ID, "PC VGA", PLATFORM)
	modes.append(make_mode(MODE_13H, "Mode 13h", SIZE_13H))
	modes.append(make_mode(MODE_X, "Mode X", Vector2i(320, 240)))
	modes.append(make_mode(TWEAKED_400, "Tweaked 400", Vector2i(320, 400)))
	modes.append(make_mode(TWEAKED_360, "Tweaked 360", Vector2i(360, 480)))


## The pixel aspect of `size` filling a 4:3 display, to two places as the canvas
## presets give it (320×200: 0.83).
static func aspect_of(size: Vector2i) -> float:
	return snappedf((4.0 / float(size.x)) / (3.0 / float(size.y)), 0.01)


## A mode of 256 colours at 6 bits, one screen of `size`.
static func make_mode(mode_id: StringName, mode_name: String, size: Vector2i) -> TargetMode:
	var screens: Array[TargetScreen] = [TargetScreen.new(SCREEN, "Screen", size, aspect_of(size))]
	var mode: TargetMode = TargetMode.new(mode_id, mode_name, screens)
	mode.colors = Palette.MAX_SIZE
	mode.bit_depth = BIT_DEPTH
	mode.start_palette = BuiltinPalettes.make(&"vga_mode13h")
	return mode
