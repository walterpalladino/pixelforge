class_name AmigaEcsProfile
extends TargetProfile
## The Amiga's Enhanced Chip Set (M7-16: Super Denise and ECS Agnus, as in the
## A500+, A600 and A3000), on the "Amiga" platform beside OCS (AmigaProfile). Only
## the modes ECS adds are here; the OCS modes, which ECS shows too, stay with the
## OCS profile.
## - "Super-HiRes" and "Super-HiRes Interlaced": 1280 pixels of about 35 ns, at
##   most 2 bitplanes (DMA bandwidth is saturated), so 4 colours, from a palette
##   of 64: only 2 bits of red, green and blue per pixel (Amiga Hardware Reference
##   Manual, Appendix C, "SuperHires Mode and Denise Color Registers"). PAL
##   1280×256 / 512, NTSC 1280×200 / 400; pixel aspects a quarter of lowres.
## New documents start from 4 greys (black, two greys, white), at 2 bits. Files:
## Deluxe Paint ILBM (AmigaIlbmFormat, CAMG 0x8020, interlaced 0x8024).

const ID: StringName = &"amiga_ecs"
const BIT_DEPTH: int = 2
const SUPERHIRES: StringName = &"superhires"
const SUPERHIRES_LACED: StringName = &"superhires_laced"


func _init() -> void:
	super(ID, "Amiga ECS", AmigaProfile.PLATFORM)
	modes.append(AmigaProfile.make_mode(SUPERHIRES, "Super-HiRes", 1280, 1, 2, BIT_DEPTH, &""))
	modes.append(AmigaProfile.make_mode(SUPERHIRES_LACED, "Super-HiRes Interlaced", 1280, 2, 2, BIT_DEPTH, &""))
	exporters.append(AmigaIlbmFormat.new())


## ILBM files whose CAMG names Super-HiRes (M7-18).
func target_of(picture: IndexedPicture) -> PackedStringArray:
	return AmigaProfile.target_in(self, picture)
