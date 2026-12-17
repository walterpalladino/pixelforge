extends GdUnitTestSuite
## M7-14: the C64 viewer programs the emulator check runs (tools/c64_viewer.gd).
## VICE itself runs in tools/check_c64_vice.gd; these check the programs' shape.


## The byte at C64 address `address` of a PRG loading at $0801.
func _at(program: PackedByteArray, address: int) -> int:
	return program[2 + address - C64Viewer.LOAD_AT]


func _koala() -> PackedByteArray:
	var file: PackedByteArray = PackedByteArray()
	file.resize(KoalaFormat.FILE_SIZE)
	file[1] = 0x60
	for at: int in range(2, file.size()):
		file[at] = at * 7 & 0xFF
	return file


func test_a_program_starts_with_sys_2061() -> void:
	var program: PackedByteArray = C64Viewer.koala(_koala())
	assert_int(program[0] | program[1] << 8).is_equal(0x0801)
	assert_object(program.slice(2, 14)).is_equal(C64Viewer.BASIC_LINE)
	# SEI first, at 2061 ($080D).
	assert_int(_at(program, C64Viewer.CODE_AT)).is_equal(0x78)


func test_the_file_lands_where_the_format_loads() -> void:
	var file: PackedByteArray = _koala()
	var program: PackedByteArray = C64Viewer.koala(file)
	assert_int(program.size()).is_equal(2 + 0x6000 - 0x0801 + file.size() - 2)
	assert_int(_at(program, 0x6000)).is_equal(file[2])
	assert_int(_at(program, 0x8710)).is_equal(file[KoalaFormat.BACKGROUND_AT])
	var art: PackedByteArray = PackedByteArray([0x00, 0x20])
	art.resize(ArtStudioFormat.FILE_SIZE)
	art[ArtStudioFormat.BORDER_AT] = 9
	assert_int(_at(C64Viewer.art_studio(art), 0x4328)).is_equal(9)
	# SpritePad: the colours end at $1FFF, the sprites start at $2000.
	var sprites: PackedByteArray = PackedByteArray([6, 1, 7])
	sprites.resize(3 + 64 * 3)
	sprites[3] = 0xAB
	var shown: PackedByteArray = C64Viewer.sprites(sprites)
	assert_int(_at(shown, 0x1FFD)).is_equal(6)
	assert_int(_at(shown, 0x2000)).is_equal(0xAB)


func test_loops_branch_back_to_their_start() -> void:
	var code: C64Viewer.Asm = C64Viewer.Asm.new()
	code.copy_1000([0x7F40] as Array[int], [0x4400] as Array[int])
	var bytes: PackedByteArray = code.bytes
	# LDX #0, 4 × (LDA abs,X; STA abs,X), INX, CPX #250, BNE back to the first LDA.
	assert_int(bytes.size()).is_equal(2 + 4 * 6 + 5)
	assert_int(bytes[bytes.size() - 2]).is_equal(0xD0)
	var after: int = C64Viewer.CODE_AT + bytes.size()
	var offset: int = bytes[bytes.size() - 1] - 256
	assert_int(after + offset).is_equal(C64Viewer.CODE_AT + 2)
	assert_int(bytes[2]).is_equal(0xBD)
	assert_int(bytes[3] | bytes[4] << 8).is_equal(0x7F40)


func test_the_modes_are_set_as_the_formats_need() -> void:
	var koala: PackedByteArray = C64Viewer.koala(_koala())
	var code: PackedByteArray = koala.slice(2 + C64Viewer.CODE_AT - C64Viewer.LOAD_AT, 2 + 0x0900 - C64Viewer.LOAD_AT)
	# Bitmap mode, multicolour, VIC bank 1.
	assert_int(_find(code, PackedByteArray([0xA9, 0x3B, 0x8D, 0x11, 0xD0]))).is_not_equal(-1)
	assert_int(_find(code, PackedByteArray([0xA9, 0x18, 0x8D, 0x16, 0xD0]))).is_not_equal(-1)
	assert_int(_find(code, PackedByteArray([0x29, 0xFC, 0x09, 0x02, 0x8D, 0x00, 0xDD]))).is_not_equal(-1)
	var art: PackedByteArray = PackedByteArray([0x00, 0x20])
	art.resize(ArtStudioFormat.FILE_SIZE)
	var hires: PackedByteArray = C64Viewer.art_studio(art)
	code = hires.slice(2 + C64Viewer.CODE_AT - C64Viewer.LOAD_AT, 2 + 0x0900 - C64Viewer.LOAD_AT)
	assert_int(_find(code, PackedByteArray([0xA9, 0x08, 0x8D, 0x16, 0xD0]))).is_not_equal(-1)
	assert_int(_find(code, PackedByteArray([0x29, 0xFC, 0x09, 0x03, 0x8D, 0x00, 0xDD]))).is_not_equal(-1)


func _find(bytes: PackedByteArray, part: PackedByteArray) -> int:
	for at: int in bytes.size() - part.size() + 1:
		if bytes.slice(at, at + part.size()) == part:
			return at
	return -1
