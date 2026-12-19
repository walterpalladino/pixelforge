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
## Files (M7-25): Deluxe Paint IIe's PBM for the 256-colour modes (VgaPbmFormat;
## a PBM of one of their sizes opens as that mode), raw screen dumps with a .pal
## of DAC values for every mode (VgaRawFormat), and PCX (VgaPcxFormat). M7-27:
## Deluxe Paint II's planar ILBM for 13h and 12h (VgaIlbmFormat; such a picture
## without CAMG opens as its mode when no Amiga could have made it).

const ID: StringName = &"vga"
const PLATFORM: String = "PC"
## The DAC's bits per channel.
const BIT_DEPTH: int = 6
const MODE_13H: StringName = &"13h"
const MODE_X: StringName = &"mode_x"
const TWEAKED_400: StringName = &"tweaked_400"
const TWEAKED_360: StringName = &"tweaked_360"
const MODE_12H: StringName = &"12h"
## The modes of 256 colours (one byte per pixel).
const MODES_256: Array[StringName] = [MODE_13H, MODE_X, TWEAKED_400, TWEAKED_360]
## The DAC registers the BIOS's default attribute registers point mode 12h's 16
## colours at (the EGA's: 0-5, 20, 7, 56-63).
const ATTRIBUTE_DAC: PackedInt32Array = [0, 1, 2, 3, 4, 5, 20, 7, 56, 57, 58, 59, 60, 61, 62, 63]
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
	exporters.append(VgaPbmFormat.new())
	exporters.append(VgaIlbmFormat.new())
	exporters.append(VgaRawFormat.new())
	exporters.append(VgaPcxFormat.new())


## A PBM (Deluxe Paint IIe) of a 256-colour mode's size opens as that mode. A
## planar ILBM without CAMG (Deluxe Paint II) opens as a mode only when no Amiga
## could have made it (older Amiga ILBMs have no CAMG either):
## - 320×200 in 7 or 8 planes is 13h: OCS and ECS show at most 6 planes (AGA
##   pictures name their mode in CAMG). 320×200 in fewer planes stays without a
##   target: it may be an NTSC LowRes picture.
## - 640×480 in 1 to 4 planes is 12h: no Amiga screen is 640×480.
func target_of(picture: IndexedPicture) -> PackedStringArray:
	if picture.chunky:
		for mode_id: StringName in MODES_256:
			if get_mode(mode_id).screens[0].size == picture.size:
				return PackedStringArray([mode_id, SCREEN])
		return PackedStringArray()
	if picture.bitplanes == 0 or picture.display_mode >= 0:
		return PackedStringArray()
	if picture.size == SIZE_13H and picture.bitplanes >= 7:
		return PackedStringArray([MODE_13H, SCREEN])
	if picture.size == get_mode(MODE_12H).screens[0].size and picture.bitplanes <= 4:
		return PackedStringArray([MODE_12H, SCREEN])
	return PackedStringArray()


## A file's 8-bit colours as the VGA's DAC takes them: each channel's value >> 2,
## as Deluxe Paint and other VGA programs load them (M7-28). Nearest rounding
## would differ: Deluxe Paint Animation writes a level v as (v << 2) | 3 (23 for
## 5), which rounds to 6.
func file_colors(picture: IndexedPicture) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for color: Color in picture.colors:
		colors.append(dac_color(color.r8 >> 2, color.g8 >> 2, color.b8 >> 2))
	return colors


## The colour of DAC values (0-63 each), exactly at 6 bits.
static func dac_color(red: int, green: int, blue: int) -> Color:
	return Color8(roundi(red * 255.0 / 63.0), roundi(green * 255.0 / 63.0), roundi(blue * 255.0 / 63.0))


## The pixel aspect of `size` filling a 4:3 display, to two places as the canvas
## presets give it (320×200: 0.83).
static func aspect_of(size: Vector2i) -> float:
	return snappedf((4.0 / float(size.x)) / (3.0 / float(size.y)), 0.01)


## The exact pixel aspect of `size` on a 4:3 display (320×200: 5 / 6), for the
## files' aspect fields.
static func exact_aspect(size: Vector2i) -> float:
	return (4.0 * float(size.y)) / (3.0 * float(size.x))


## A colour's DAC value for each channel, 0-63.
static func dac_of(color: Color) -> PackedByteArray:
	return PackedByteArray([roundi(color.r * 63.0), roundi(color.g * 63.0), roundi(color.b * 63.0)])


## Why `shown` cannot be written for `mode`: not the screen's size, or entries
## past the mode's colours (mode 12h). Empty when it can.
static func picture_problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var size: Vector2i = mode.screens[0].size
	if shown.size != size:
		found.append("The picture is %d×%d; %s is %d×%d." % [shown.size.x, shown.size.y, mode.name, size.x, size.y])
		return found
	var outside: int = 0
	for y: int in shown.size.y:
		for x: int in shown.size.x:
			if shown.index_at(x, y) >= mode.colors:
				outside += 1
	if outside > 0:
		found.append("%d pixels use entries past the first %d: Image > Fix Clashes mends them." % [outside, mode.colors])
	return found


## What every VGA file loses: colours finer than the DAC's 6 bits are rounded.
static func picture_warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for color: Color in shown.colors.slice(0, mode.colors):
		if Palette.snap(color, BIT_DEPTH) != color:
			found.append("Colours were rounded to 6 bits per channel.")
			break
	return found


## The picture as a file keeps it: `mode.colors` entries at 6 bits (black past
## the palette), each pixel's index (clear pixels as the background), the
## screen's exact aspect.
static func picture_of(shown: AttributePicture, mode: TargetMode) -> IndexedPicture:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in mode.colors:
		colors.append(Palette.snap(shown.colors[index], BIT_DEPTH) if index < shown.colors.size() else Color.BLACK)
	var picture: IndexedPicture = IndexedPicture.create(shown.size, colors)
	for y: int in shown.size.y:
		for x: int in shown.size.x:
			IndexImage.put(picture.pixels, x, y, shown.index_at(x, y), IndexImage.OPAQUE)
	picture.pixel_aspect = exact_aspect(shown.size)
	return picture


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
