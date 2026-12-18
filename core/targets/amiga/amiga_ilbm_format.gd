class_name AmigaIlbmFormat
extends TargetExporter
## Deluxe Paint ILBM for an Amiga screen mode (M7-18), for Amiga OCS and ECS:
## - `CAMG` with the mode's display mode and the PAL (0x21000) or NTSC (0x11000)
##   monitor ID (AmigaProfile.camg_of(): HiRes Interlaced PAL is 0x29004);
## - the mode's number of bitplanes (5 LowRes, 4 HiRes, 6 Extra Half-Brite,
##   2 Super-HiRes), whatever the palette's size;
## - the colour map of the mode's colour registers at 4 bits per channel (Extra
##   Half-Brite: entries 0-31 only, the machine makes 32-63), padded with black;
## - HAM (M7-20): 6 planes of HAM6 codes (HamRule.encode_row()) and the 16 base
##   colours; a picture breaking HAM is refused;
## - the cycle ranges as `CRNG`, and the screen's pixel aspect;
## - no mask plane: clear pixels are written as the background colour.
## Opening such a file needs no reader of its own: IlbmCodec reads it and
## AmigaProfile.target_of() gives the document its mode.


func _init() -> void:
	super(&"amiga_ilbm", "Deluxe Paint ILBM", "iff")
	keeps_cycling = true


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if not AmigaProfile.CAMG_MODES.has(mode.id):
		found.append("%s cannot be written as an ILBM." % mode.name)
		return found
	if _screen_of(shown, mode) == null:
		found.append("The picture is %d×%d; %s is %s." % [shown.size.x, shown.size.y, mode.name,
			" or ".join(mode.screens.map(func(screen: TargetScreen) -> String:
				return "%d×%d" % [screen.size.x, screen.size.y]))])
	var outside: int = 0
	for y: int in shown.size.y:
		for x: int in shown.size.x:
			if shown.index_at(x, y) >= mode.colors:
				outside += 1
	if outside > 0:
		found.append("%d pixels use entries past the first %d: Image > Fix Clashes mends them." % [outside, mode.colors])
	if mode is HamMode and found.is_empty():
		var broken: int = 0
		for clash: TargetClash in HamRule.new().check(shown.picture, shown.background,
				Rect2i(Vector2i.ZERO, shown.size), shown.colors):
			broken += clash.rect.get_area()
		if broken > 0:
			found.append("%d pixels break HAM: Image > Fix Clashes mends them." % broken)
	return found


func warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for cycle: CycleRange in shown.ranges:
		if cycle.active and cycle.mode == CycleRange.Mode.SMOOTH:
			found.append("Deluxe Paint has no Smooth cycling: those ranges cycle as Step.")
			break
	if shown.blended:
		found.append("Deluxe Paint has no palette blending: the file keeps the active palette.")
	var kept: PackedColorArray = shown.colors.slice(0, mode.colors)
	for color: Color in kept:
		if Palette.snap(color, mode.bit_depth) != color:
			found.append("Colours were rounded to %d bits per channel." % mode.bit_depth)
			break
	if mode.derive(kept).slice(0, kept.size()) != kept:
		found.append("Entries the machine makes from others were left to it: the file keeps only their sources.")
	return found


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var screen: TargetScreen = _screen_of(shown, mode)
	var ham: bool = mode is HamMode
	var registers: int = HamRule.BASES if ham else mode.free_colors()
	var picture: IndexedPicture = IndexedPicture.create(shown.size, shown.colors.slice(0, mode.colors))
	var lookup: HamRule.Lookup = HamRule.Lookup.new(shown.colors) if ham else null
	for y: int in shown.size.y:
		var row: PackedInt32Array = PackedInt32Array()
		for x: int in shown.size.x:
			row.append(shown.index_at(x, y))
		if ham:
			row = HamRule.encode_row(row, lookup)
		for x: int in shown.size.x:
			IndexImage.put(picture.pixels, x, y, row[x], IndexImage.OPAQUE)
	for cycle: CycleRange in shown.ranges:
		picture.ranges.append(cycle.clone())
	picture.pixel_aspect = screen.pixel_aspect
	var options: IlbmCodec.WriteOptions = IlbmCodec.WriteOptions.new()
	options.planes = planes_of(mode)
	options.colors = registers
	options.four_bit = true
	options.display_mode = AmigaProfile.camg_of(mode.id, screen.id)
	options.mask = false
	return IlbmCodec.write(picture, options)


## Bitplanes for the mode's colours (64: 6; HAM: 6).
static func planes_of(mode: TargetMode) -> int:
	if mode is HamMode:
		return HamMode.PLANES
	var planes: int = 1
	while 1 << planes < mode.colors:
		planes += 1
	return planes


## The screen the picture is for: the export's, else the one of its size.
func _screen_of(shown: AttributePicture, mode: TargetMode) -> TargetScreen:
	var named: TargetScreen = mode.get_screen(shown.screen_id)
	if named != null and named.size == shown.size:
		return named
	for screen: TargetScreen in mode.screens:
		if screen.size == shown.size:
			return screen
	return null
