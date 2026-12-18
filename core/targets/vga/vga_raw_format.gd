class_name VgaRawFormat
extends TargetExporter
## A raw VGA screen dump (M7-25): the bytes of video memory at A000:0000 as code
## copies them in, and beside it a .pal of 768 bytes, 256 entries of red, green
## and blue at 0-63, as written to the DAC (port 0x3C9 after 0 at 0x3C8).
## - Mode 13h: one byte per pixel, row by row (64,000 bytes).
## - Mode X and the other tweaked modes: unchained, so plane by plane: plane p
##   holds the pixels whose x mod 4 is p, row by row (width / 4 bytes a row);
##   plane 0 first. Each plane is written with the map mask set to that plane.
## - Mode 12h: 4 bitplanes, plane p holding bit p of each pixel, 8 pixels a byte
##   leftmost in bit 7 (80 bytes a row); plane 0 first, 38,400 bytes each. Its 16
##   colours sit in the .pal at the DAC registers the BIOS's default attribute
##   registers point at (0-5, 20, 7, 56-63), so loading all 768 bytes shows them.
## The dump has no header: reading it back needs the mode, so it is not offered
## for import.

const PALETTE_EXTENSION: String = "pal"
const PALETTE_SIZE: int = 768


func _init() -> void:
	super(&"vga_raw", "Raw screen dump", "raw")


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	return VgaProfile.picture_problems(shown, mode)


func warnings(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	# Cycling left out is told by EditorSession.export_target().
	return VgaProfile.picture_warnings(shown, mode)


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	return dump(VgaProfile.picture_of(shown, mode).indices(), shown.size, mode.id)


func companions(shown: AttributePicture, mode: TargetMode) -> Dictionary[String, PackedByteArray]:
	return {PALETTE_EXTENSION: palette_file(VgaProfile.picture_of(shown, mode).colors, mode.id)}


## Video memory for one index per pixel (row by row) of `size` in mode `mode_id`.
static func dump(indices: PackedByteArray, size: Vector2i, mode_id: StringName) -> PackedByteArray:
	if mode_id == VgaProfile.MODE_13H:
		return indices.duplicate()
	var memory: PackedByteArray = PackedByteArray()
	if mode_id == VgaProfile.MODE_12H:
		@warning_ignore("integer_division")
		var row_bytes: int = (size.x + 7) / 8
		for plane: int in 4:
			var bits: PackedByteArray = PackedByteArray()
			bits.resize(row_bytes * size.y)
			for y: int in size.y:
				for x: int in size.x:
					if indices[y * size.x + x] & (1 << plane):
						@warning_ignore("integer_division")
						bits[y * row_bytes + x / 8] |= 0x80 >> x % 8
			memory.append_array(bits)
		return memory
	for plane: int in 4:
		for y: int in size.y:
			for x: int in range(plane, size.x, 4):
				memory.append(indices[y * size.x + x])
	return memory


## One index per pixel (row by row) back from `memory`, the inverse of dump().
static func undump(memory: PackedByteArray, size: Vector2i, mode_id: StringName) -> PackedByteArray:
	if mode_id == VgaProfile.MODE_13H:
		return memory.slice(0, size.x * size.y)
	var indices: PackedByteArray = PackedByteArray()
	indices.resize(size.x * size.y)
	var at: int = 0
	if mode_id == VgaProfile.MODE_12H:
		@warning_ignore("integer_division")
		var row_bytes: int = (size.x + 7) / 8
		for plane: int in 4:
			for y: int in size.y:
				for x: int in size.x:
					@warning_ignore("integer_division")
					if memory[plane * row_bytes * size.y + y * row_bytes + x / 8] & (0x80 >> x % 8):
						indices[y * size.x + x] |= 1 << plane
		return indices
	for plane: int in 4:
		for y: int in size.y:
			for x: int in range(plane, size.x, 4):
				indices[y * size.x + x] = memory[at]
				at += 1
	return indices


## The 768-byte DAC palette of `colors` (6-bit values; black past them); mode
## 12h's 16 at the registers the default attribute registers name.
static func palette_file(colors: PackedColorArray, mode_id: StringName) -> PackedByteArray:
	var dac: PackedByteArray = PackedByteArray()
	dac.resize(PALETTE_SIZE)
	for index: int in mini(colors.size(), 256):
		var register: int = index
		if mode_id == VgaProfile.MODE_12H:
			if index >= VgaProfile.ATTRIBUTE_DAC.size():
				break
			register = VgaProfile.ATTRIBUTE_DAC[index]
		var values: PackedByteArray = VgaProfile.dac_of(colors[index])
		for channel: int in 3:
			dac[register * 3 + channel] = values[channel]
	return dac
