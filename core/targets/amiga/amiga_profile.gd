class_name AmigaProfile
extends TargetProfile
## The Amiga's original chip set, OCS (M7-15), on the "Amiga" platform. ECS
## (M7-16) comes as a profile of its own beside it ("amiga_ecs", "Amiga ECS").
## No attribute cells: a mode's limits are its number of bitplanes (2^planes
## palette entries) and 12-bit colour (4 bits per channel, 4,096 colours). The
## palette is free.
## - "LowRes" and "LowRes Interlaced": 5 planes, 32 colours.
## - "HiRes" and "HiRes Interlaced": 4 planes, 16 colours.
## - "Extra Half-Brite" and "Extra Half-Brite Interlaced" (M7-17): LowRes with 6
##   planes, 64 colours, entries 32-63 being 0-31 at half brightness
##   (ExtraHalfBriteMode); ILBM files with CAMG's EHB bit open as these.
## Each has a PAL screen (256 or 512 lines) and an NTSC one (200 or 400 lines).
## Pixel aspects follow the canvas presets (PAL lowres 1.07, NTSC lowres 0.83):
## hires halves them, interlace doubles them. New documents start from the
## DawnBringer palette of the mode's size, at 4 bits per channel.
##
## Not here (yet): overscan sizes (they depend on the monitor and the Overscan
## preferences, so there is no one size to offer), the ILBM format with CAMG
## (M7-18), the bitplane view (M7-19) and HAM (M7-20).

const ID: StringName = &"amiga_ocs"
const PLATFORM: String = "Amiga"
const BIT_DEPTH: int = 4
const PAL: StringName = &"pal"
const NTSC: StringName = &"ntsc"
const LOWRES: StringName = &"lowres"
const LOWRES_LACED: StringName = &"lowres_laced"
const HIRES: StringName = &"hires"
const HIRES_LACED: StringName = &"hires_laced"
const EHB: StringName = &"ehb"
const EHB_LACED: StringName = &"ehb_laced"
## Width over height of a lowres, non-interlaced pixel.
const PAL_ASPECT: float = 1.07
const NTSC_ASPECT: float = 0.83


func _init() -> void:
	super(ID, "Amiga OCS", PLATFORM)
	modes.append(make_mode(LOWRES, "LowRes", 320, 1, 5, BIT_DEPTH, &"db32"))
	modes.append(make_mode(LOWRES_LACED, "LowRes Interlaced", 320, 2, 5, BIT_DEPTH, &"db32"))
	modes.append(make_mode(HIRES, "HiRes", 640, 1, 4, BIT_DEPTH, &"db16"))
	modes.append(make_mode(HIRES_LACED, "HiRes Interlaced", 640, 2, 4, BIT_DEPTH, &"db16"))
	modes.append(ExtraHalfBriteMode.new(EHB, "Extra Half-Brite", 1))
	modes.append(ExtraHalfBriteMode.new(EHB_LACED, "Extra Half-Brite Interlaced", 2))


## CAMG display mode bits.
const CAMG_EHB: int = 0x80


## An ILBM's display mode (CAMG) and size: Extra Half-Brite pictures of 64
## colours whose size is one of the EHB screens.
func target_of(picture: IndexedPicture) -> PackedStringArray:
	if picture.display_mode < 0 or picture.display_mode & CAMG_EHB == 0 or picture.colors.size() != 64:
		return PackedStringArray()
	for mode_id: StringName in [EHB, EHB_LACED]:
		for screen: TargetScreen in get_mode(mode_id).screens:
			if screen.size == picture.size:
				return PackedStringArray([mode_id, screen.id])
	return PackedStringArray()


## The number of colours `planes` bitplanes give.
static func colors_of(planes: int) -> int:
	return 1 << planes


## A mode `width` pixels wide (320 lowres, 640 hires, 1280 super-hires), `lace`
## times the lines (1, or 2 interlaced), with `planes` bitplanes and `bits` per
## channel; new documents start from the built-in palette `start` (greys when
## empty).
static func make_mode(mode_id: StringName, mode_name: String, width: int, lace: int, planes: int,
		bits: int, start: StringName) -> TargetMode:
	var mode: TargetMode = TargetMode.new(mode_id, mode_name, screens_of(width, lace))
	set_up(mode, planes, bits, start)
	return mode


## The PAL and NTSC screens of a mode `width` wide, `lace` times the lines.
static func screens_of(width: int, lace: int) -> Array[TargetScreen]:
	var across: float = float(lace) * 320.0 / float(width)
	var screens: Array[TargetScreen] = [
		TargetScreen.new(PAL, "PAL", Vector2i(width, 256 * lace), snappedf(PAL_ASPECT * across + 0.0001, 0.01)),
		TargetScreen.new(NTSC, "NTSC", Vector2i(width, 200 * lace), snappedf(NTSC_ASPECT * across + 0.0001, 0.01)),
	]
	return screens


## Colours (2^planes), bit depth, starting palette and the bitplane rule.
static func set_up(mode: TargetMode, planes: int, bits: int, start: StringName) -> void:
	mode.colors = colors_of(planes)
	mode.bit_depth = bits
	mode.start_palette = BuiltinPalettes.make(start) if not start.is_empty() else null
	mode.rules.append(IndexLimitRule.new(mode.colors, "%d colours (%d bitplanes)" % [mode.colors, planes]))
