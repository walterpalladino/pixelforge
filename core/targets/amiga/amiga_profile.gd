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
## Files (M7-18): Deluxe Paint ILBM (AmigaIlbmFormat) with the mode's CAMG
## display mode; an ILBM whose CAMG and size name one of the modes opens as it
## (target_of()).
##
## Attribute views (M7-19): Bitplanes (each pixel's index as a grey), then each
## plane alone (BitplaneView).
##
## - "HAM" and "HAM Interlaced" (M7-20): LowRes hold-and-modify (HamMode,
##   HamRule), up to 256 of HAM's 4,096 colours; view HAM Codes.
##
## Not here (yet): overscan sizes (they depend on the monitor and the Overscan
## preferences, so there is no one size to offer).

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
const HAM: StringName = &"ham"
const HAM_LACED: StringName = &"ham_laced"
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
	modes.append(HamMode.new(HAM, "HAM", 1))
	modes.append(HamMode.new(HAM_LACED, "HAM Interlaced", 2))
	exporters.append(AmigaIlbmFormat.new())


## CAMG display mode bits (graphics/modeid.h, graphics/view.h).
const CAMG_LACE: int = 0x4
const CAMG_SUPERHIRES: int = 0x20
const CAMG_EHB: int = 0x80
const CAMG_HAM: int = 0x800
const CAMG_HIRES: int = 0x8000
## Monitor IDs, in the bits CAMG_MONITOR selects.
const CAMG_MONITOR: int = 0xFFFF1000
const CAMG_PAL: int = 0x21000
const CAMG_NTSC: int = 0x11000
## Each mode's display mode bits, without the monitor.
const CAMG_MODES: Dictionary[StringName, int] = {
	&"lowres": 0x0, &"lowres_laced": 0x4,
	&"hires": 0x8000, &"hires_laced": 0x8004,
	&"ehb": 0x80, &"ehb_laced": 0x84,
	&"ham": 0x800, &"ham_laced": 0x804,
	&"superhires": 0x8020, &"superhires_laced": 0x8024,
}


func target_of(picture: IndexedPicture) -> PackedStringArray:
	return target_in(self, picture)


## The CAMG display mode of a mode and screen: its bits with the PAL or NTSC
## monitor ID ("HiRes Interlaced", PAL: 0x29004); -1 for a mode not in CAMG_MODES.
static func camg_of(mode_id: StringName, screen_id: StringName) -> int:
	if not CAMG_MODES.has(mode_id):
		return -1
	return CAMG_MODES[mode_id] | (CAMG_PAL if screen_id == PAL else CAMG_NTSC)


## The mode a CAMG display mode names (by its bits: the monitor is left to the
## size, as older files have none); empty for HiRes HAM (not on OCS).
static func mode_of_camg(camg: int) -> StringName:
	var bits: int = camg & CAMG_LACE
	if camg & CAMG_HAM:
		if camg & CAMG_HIRES:
			return &""
		bits = camg & (CAMG_LACE | CAMG_HAM)
	elif camg & CAMG_EHB:
		bits = camg & (CAMG_LACE | CAMG_EHB)
	elif camg & CAMG_HIRES:
		bits = camg & (CAMG_LACE | CAMG_HIRES | CAMG_SUPERHIRES)
	for mode_id: StringName in CAMG_MODES:
		if CAMG_MODES[mode_id] == bits:
			return mode_id
	return &""


## The mode and screen of `profile` an ILBM was made for: its CAMG names one of
## the profile's modes, its size is one of that mode's screens, and its pixels
## use no entry past the mode's colours. Empty otherwise.
static func target_in(profile: TargetProfile, picture: IndexedPicture) -> PackedStringArray:
	if picture.display_mode < 0:
		return PackedStringArray()
	var mode: TargetMode = profile.get_mode(mode_of_camg(picture.display_mode))
	if mode == null or picture.highest_index() >= mode.colors:
		return PackedStringArray()
	for screen: TargetScreen in mode.screens:
		if screen.size == picture.size:
			return PackedStringArray([mode.id, screen.id])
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
	mode.attribute_views = BitplaneView.all_of(planes)
