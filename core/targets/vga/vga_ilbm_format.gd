class_name VgaIlbmFormat
extends TargetExporter
## Deluxe Paint II's LBM on the PC (M7-27): planar IFF "ILBM", as Deluxe Paint II
## v1.0 (1988) saves every picture, also its 256-colour ones (it cannot read
## Deluxe Paint IIe's PBM). Mode 13h ("dp f") as 8 planes and 256 colours, mode
## 12h ("dp k") as 4 planes and 16; ByteRun1, no mask, no `CAMG`; `BMHD` aspect
## 5:6 and 1:1 and the page the picture's size, as its sample pictures have them.
## The colour map is at 8 bits from the 6-bit colours (v × 255 / 63: 170, 85, as
## Deluxe Paint II writes the EGA colours); it loads them into the DAC as value
## >> 2, which gives each 6-bit value back. Deluxe Paint II has 4 cycle ranges
## and always writes 4 `CRNG` chunks, the unused ones 0 to 0.
## Opening needs no reader of its own: IlbmCodec reads planar ILBM and
## VgaProfile.target_of() gives such a picture of 13h's or 12h's size its mode.

## The cycle ranges Deluxe Paint II keeps.
const RANGES: int = 4
## The modes Deluxe Paint II paints in.
const MODES: Array[StringName] = [VgaProfile.MODE_13H, VgaProfile.MODE_12H]


func _init() -> void:
	super(&"vga_ilbm", "Deluxe Paint II ILBM", "lbm", MODES.duplicate())
	keeps_cycling = true


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	return VgaProfile.picture_problems(shown, mode)


func warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = VgaPbmFormat.deluxe_paint_warnings(shown, mode)
	if shown.ranges.size() > RANGES:
		found.append("Deluxe Paint II has %d cycle ranges: the first %d were kept." % [RANGES, RANGES])
	return found


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var picture: IndexedPicture = VgaProfile.picture_of(shown, mode)
	for cycle: CycleRange in shown.ranges.slice(0, RANGES):
		picture.ranges.append(cycle.clone())
	var options: IlbmCodec.WriteOptions = IlbmCodec.WriteOptions.new()
	options.planes = planes_of(mode)
	options.colors = mode.colors
	options.mask = false
	options.cycle_slots = RANGES
	return IlbmCodec.write(picture, options)


## The bitplanes of a mode's colours (256: 8, 16: 4).
static func planes_of(mode: TargetMode) -> int:
	var planes: int = 1
	while 1 << planes < mode.colors:
		planes += 1
	return planes
