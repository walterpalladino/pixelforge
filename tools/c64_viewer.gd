class_name C64Viewer
extends RefCounted
## C64 programs that show a picture file as the machine does (M7-14), for
## checking PixelForge's C64 exports in an emulator (tools/check_c64_vice.gd).
## Each program is one PRG loading at $0801: a BASIC line "10 SYS 2061", a few
## bytes of 6502 code, then the file's data at the address the format loads to.
## The code sets the VIC-II up for the format and copies what the chip reads from
## elsewhere (screen RAM, colour RAM), then waits with interrupts off.
##
## The code is written byte by byte here (Asm), so no assembler is needed.
## - Koala (koala()): data at $6000; VIC bank 1, bitmap $6000, screen RAM copied
##   to $4400, colour RAM to $D800, background and border from the file's last
##   byte; multicolour bitmap mode.
## - Art Studio (art_studio()): data at $2000; bank 0, bitmap $2000, screen RAM
##   copied to $0400, border from the byte after the screen RAM; hires bitmap mode.
## - SpritePad 1.8 (sprites()): the whole file at $1FFD, so the 3 colour bytes
##   end at $1FFF and the sprites start at $2000 (pointers $80 on). Text screen
##   cleared to spaces; up to 8 sprites side by side at the top left of the
##   screen (X 24, 48, … Y 50), each sprite's colour and multicolour flag taken
##   from its 64th byte by the C64 itself.

const LOAD_AT: int = 0x0801
const CODE_AT: int = 0x080D
## 10 SYS 2061
const BASIC_LINE: PackedByteArray = [0x0B, 0x08, 0x0A, 0x00, 0x9E, 0x32, 0x30, 0x36, 0x31, 0x00, 0x00, 0x00]
const SPRITES_AT: int = 0x2000
const MAX_SPRITES: int = 8
## Where the first sprite sits (sprite coordinates: the screen's top left corner).
const SPRITE_X: int = 24
const SPRITE_Y: int = 50


## A PRG: the load address, the BASIC line, `code`, zeros up to `data_at`, then
## `data`. Empty when the code would run into the data.
static func program(code: PackedByteArray, data: PackedByteArray, data_at: int) -> PackedByteArray:
	if CODE_AT + code.size() > data_at:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray([LOAD_AT & 0xFF, LOAD_AT >> 8])
	bytes.append_array(BASIC_LINE)
	bytes.append_array(code)
	bytes.resize(2 + data_at - LOAD_AT)
	bytes.append_array(data)
	return bytes


## Shows a Koala Painter file (KoalaFormat: load address $6000, 10,003 bytes).
static func koala(file: PackedByteArray) -> PackedByteArray:
	var code: Asm = Asm.new()
	code.sei()
	code.store(0x3B, 0xD011)
	code.store(0x18, 0xD016)
	code.store(0x18, 0xD018)
	code.bank(1)
	code.lda(0x8710)
	code.sta(0xD021)
	code.sta(0xD020)
	code.copy_1000([0x7F40, 0x8328] as Array[int], [0x4400, 0xD800] as Array[int])
	code.halt()
	return program(code.bytes, file.slice(2), 0x6000)


## Shows an Art Studio file (ArtStudioFormat: load address $2000).
static func art_studio(file: PackedByteArray) -> PackedByteArray:
	var code: Asm = Asm.new()
	code.sei()
	code.store(0x3B, 0xD011)
	code.store(0x08, 0xD016)
	code.store(0x18, 0xD018)
	code.bank(0)
	code.lda(0x4328)
	code.sta(0xD020)
	code.copy_1000([0x3F40] as Array[int], [0x0400] as Array[int])
	code.halt()
	return program(code.bytes, file.slice(2), 0x2000)


## Shows the first 8 sprites of a SpritePad 1.8 file (SpritePadFormat).
static func sprites(file: PackedByteArray) -> PackedByteArray:
	var count: int = mini(MAX_SPRITES, floori(float(file.size() - 3) / 64))
	var code: Asm = Asm.new()
	code.sei()
	code.fill_screen(0x20)
	code.lda(SPRITES_AT - 3)
	code.sta(0xD020)
	code.sta(0xD021)
	code.lda(SPRITES_AT - 2)
	code.sta(0xD025)
	code.lda(SPRITES_AT - 1)
	code.sta(0xD026)
	for sprite: int in MAX_SPRITES:
		var attributes: int = SPRITES_AT + sprite * 64 + 63
		code.store(floori(float(SPRITES_AT) / 64) + sprite, 0x07F8 + sprite)
		code.store(SPRITE_X + sprite * 24, 0xD000 + sprite * 2)
		code.store(SPRITE_Y, 0xD001 + sprite * 2)
		code.lda(attributes)
		code.and_value(0x0F)
		code.sta(0xD027 + sprite)
		# Bit 7 (multicolour) into a byte at $02, sprite 0 ending in bit 0.
		code.lda(attributes)
		code.asl()
		code.ror_zero_page(0x02)
	code.lda(0x0002)
	code.sta(0xD01C)
	code.lda_value(0)
	for register: int in [0xD010, 0xD017, 0xD01D, 0xD01B]:
		code.sta(register)
	code.store((1 << count) - 1, 0xD015)
	code.halt()
	return program(code.bytes, file, SPRITES_AT - 3)


## 6502 code, written at CODE_AT on.
class Asm:
	var bytes: PackedByteArray = PackedByteArray()

	func here() -> int:
		return CODE_AT + bytes.size()

	func _absolute(opcode: int, address: int) -> void:
		bytes.append_array(PackedByteArray([opcode, address & 0xFF, (address >> 8) & 0xFF]))

	func sei() -> void:
		bytes.append(0x78)

	func lda_value(value: int) -> void:
		bytes.append_array(PackedByteArray([0xA9, value & 0xFF]))

	func lda(address: int) -> void:
		_absolute(0xAD, address)

	func sta(address: int) -> void:
		_absolute(0x8D, address)

	func lda_x(address: int) -> void:
		_absolute(0xBD, address)

	func sta_x(address: int) -> void:
		_absolute(0x9D, address)

	func and_value(value: int) -> void:
		bytes.append_array(PackedByteArray([0x29, value & 0xFF]))

	func ora_value(value: int) -> void:
		bytes.append_array(PackedByteArray([0x09, value & 0xFF]))

	func asl() -> void:
		bytes.append(0x0A)

	func ror_zero_page(address: int) -> void:
		bytes.append_array(PackedByteArray([0x66, address & 0xFF]))

	## LDA #value, STA address.
	func store(value: int, address: int) -> void:
		lda_value(value)
		sta(address)

	## The VIC-II sees 16 KB bank `bank` (0: $0000, 1: $4000): CIA 2 port A.
	func bank(number: int) -> void:
		lda(0xDD02)
		ora_value(0x03)
		sta(0xDD02)
		lda(0xDD00)
		and_value(0xFC)
		ora_value(3 - number)
		sta(0xDD00)

	## Copies 1,000 bytes from each of `sources` to the matching `targets`, in
	## four runs of 250.
	func copy_1000(sources: Array[int], targets: Array[int]) -> void:
		bytes.append_array(PackedByteArray([0xA2, 0x00]))
		var loop: int = here()
		for at: int in sources.size():
			for run: int in 4:
				lda_x(sources[at] + run * 250)
				sta_x(targets[at] + run * 250)
		_count_to_250(loop)

	## Puts `value` in all 1,000 bytes of the screen at $0400.
	func fill_screen(value: int) -> void:
		lda_value(value)
		bytes.append_array(PackedByteArray([0xA2, 0x00]))
		var loop: int = here()
		for run: int in 4:
			sta_x(0x0400 + run * 250)
		_count_to_250(loop)

	## INX, CPX #250, BNE `loop`.
	func _count_to_250(loop: int) -> void:
		bytes.append_array(PackedByteArray([0xE8, 0xE0, 250, 0xD0]))
		bytes.append((loop - (here() + 1)) & 0xFF)

	## JMP to itself.
	func halt() -> void:
		_absolute(0x4C, here())
