class_name ExtraHalfBriteMode
extends TargetMode
## Amiga Extra Half-Brite (M7-17): LowRes with 6 bitplanes. Entries 0-31 are free
## colour registers; entries 32-63 have no registers of their own: the hardware
## shows entry n − 32 at half brightness, each 4-bit channel shifted right one
## bit (0xF → 0x7). Documents keep all 64 entries; 32-63 are made from 0-31
## (derive()), cannot be edited, and follow when 0-31 change or move.

const SOURCES: int = 32


func _init(mode_id: StringName, mode_name: String, lace: int) -> void:
	super(mode_id, mode_name, AmigaProfile.screens_of(320, lace))
	AmigaProfile.set_up(self, 6, AmigaProfile.BIT_DEPTH, &"db32")


func derived_from(index: int) -> int:
	return index - SOURCES if index >= SOURCES and index < SOURCES * 2 else -1


## Entries 32-63 made from 0-31 (missing sources are black): always 64 entries.
func derive(colors_in: PackedColorArray) -> PackedColorArray:
	var made: PackedColorArray = colors_in.slice(0, SOURCES)
	while made.size() < SOURCES:
		made.append(Color.BLACK)
	for at: int in SOURCES:
		made.append(half(made[at]))
	return made


## A colour at half brightness as the hardware makes it: each channel at 4 bits,
## shifted right one bit.
static func half(color: Color) -> Color:
	return Color8((roundi(color.r * 15.0) >> 1) * 17, (roundi(color.g * 15.0) >> 1) * 17,
		(roundi(color.b * 15.0) >> 1) * 17)
