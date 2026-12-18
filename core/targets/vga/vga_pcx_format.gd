class_name VgaPcxFormat
extends TargetExporter
## PC Paintbrush PCX for every VGA mode (M7-25): the 256-colour modes as 8-bit
## PCX with the 256-colour palette at the end, mode 12h as 16 colours in 4 planes
## of 1 bit with the colours in the header, as EGA/VGA programs read them.
## Colours are written at 8 bits from the 6-bit ones: VGA programs load them into
## the DAC as value >> 2, which gives each 6-bit value back.


func _init() -> void:
	super(&"vga_pcx", "PC Paintbrush PCX", "pcx")


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	return VgaProfile.picture_problems(shown, mode)


func warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	# Cycling left out is told by EditorSession.export_target().
	return VgaProfile.picture_warnings(shown, mode)


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var picture: IndexedPicture = VgaProfile.picture_of(shown, mode)
	if mode.colors <= 16:
		return PcxCodec.write_planar(picture)
	return PcxCodec.write(picture)
