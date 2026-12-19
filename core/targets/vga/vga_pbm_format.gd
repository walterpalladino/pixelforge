class_name VgaPbmFormat
extends TargetExporter
## Deluxe Paint IIe's LBM for the VGA's 256-colour modes (M7-25): IFF "PBM ", one
## byte per pixel, ByteRun1 rows, `BMHD` with 8 planes and the screen's aspect
## (5:6 for 320×200), `CMAP` of 256 entries and one `CRNG` per cycle range.
## The colour map is at 8 bits per channel from the 6-bit colours: Deluxe Paint
## loads it into the DAC as value >> 2, which gives each 6-bit value back.
## Opening needs no reader of its own: IlbmCodec reads PBM and VgaProfile.
## target_of() gives a PBM of a 256-colour mode's size its mode.


func _init() -> void:
	super(&"vga_pbm", "Deluxe Paint LBM", "lbm", VgaProfile.MODES_256.duplicate())
	keeps_cycling = true


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	return VgaProfile.picture_problems(shown, mode)


func warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	return deluxe_paint_warnings(shown, mode)


## What a Deluxe Paint file loses: colours finer than 6 bits, Smooth cycling and
## palette blending.
static func deluxe_paint_warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = VgaProfile.picture_warnings(shown, mode)
	for cycle: CycleRange in shown.ranges:
		if cycle.active and cycle.mode == CycleRange.Mode.SMOOTH:
			found.append("Deluxe Paint has no Smooth cycling: those ranges cycle as Step.")
			break
	if shown.blended:
		found.append("Deluxe Paint has no palette blending: the file keeps the active palette.")
	return found


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var picture: IndexedPicture = VgaProfile.picture_of(shown, mode)
	for cycle: CycleRange in shown.ranges:
		picture.ranges.append(cycle.clone())
	var options: IlbmCodec.WriteOptions = IlbmCodec.WriteOptions.new()
	options.chunky = true
	options.colors = Palette.MAX_SIZE
	return IlbmCodec.write(picture, options)
