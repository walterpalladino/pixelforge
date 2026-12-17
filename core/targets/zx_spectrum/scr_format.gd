class_name ScrFormat
extends TargetExporter
## The ZX Spectrum's screen file (M7-09): a dump of its 6,912 bytes of screen
## memory. 6,144 bytes of bitmap, one bit per pixel (1: ink, 0: paper; bit 7 the
## leftmost), 32 bytes a row, with the rows in the machine's order: three thirds
## of 64 rows, each holding the first row of its 8 character rows, then their
## second rows, and so on. Then 768 attribute bytes, one per 8×8 cell, row by row:
## bit 7 FLASH, bit 6 BRIGHT, bits 5-3 paper, bits 2-0 ink (colours G R B, as the
## palette's entries 0-7; BRIGHT adds 8).
##
## Writing takes each cell's ink and paper from the Ink & Paper view (kept
## colours first, so a cell all paper keeps its ink); a cell with no ink takes
## black, or white on black paper. Reading keeps every cell's ink and paper, so
## writing again gives the same bytes, except the bitmap of a cell whose ink and
## paper are the same colour (no pixel can tell them apart).

const BITMAP_SIZE: int = 6144
const ATTRIBUTES_SIZE: int = 768
const FILE_SIZE: int = BITMAP_SIZE + ATTRIBUTES_SIZE
const COLUMNS: int = 32
const ROWS: int = 24
const CELL: int = 8
const FLASH_BIT: int = 0x80
const BRIGHT_BIT: int = 0x40


func _init() -> void:
	super(&"scr", "ZX Spectrum screen", "scr", [&"screen"] as Array[StringName])


## Where row `y` (0-191), byte `column` (0-31) of the picture sits in the bitmap.
static func bitmap_address(y: int, column: int) -> int:
	return ((y & 0xC0) << 5) | ((y & 0x07) << 8) | ((y & 0x38) << 2) | column


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if shown.size != ZxSpectrumProfile.SCREEN_SIZE:
		found.append("A .scr screen is %d×%d; the picture is %d×%d." % [ZxSpectrumProfile.SCREEN_SIZE.x,
			ZxSpectrumProfile.SCREEN_SIZE.y, shown.size.x, shown.size.y])
		return found
	var broken: int = 0
	for rule: TargetRule in mode.rules:
		broken += rule.check(shown.picture, shown.background, Rect2i(Vector2i.ZERO, shown.size)).size()
	if broken > 0:
		found.append("%s the Spectrum's limits: Image > Fix Clashes mends them." %
			("1 cell breaks" if broken == 1 else "%d cells break" % broken))
	return found


func write(shown: AttributePicture, _mode: TargetMode) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(FILE_SIZE)
	var view: SpectrumAttributeView = SpectrumAttributeView.new(Vector2i(CELL, CELL))
	for row: int in ROWS:
		for column: int in COLUMNS:
			var place: Rect2i = Rect2i(column * CELL, row * CELL, CELL, CELL)
			var kept: PackedInt32Array = view.attribute_of(shown, place)
			var ink: int = kept[SpectrumAttributeView.INK]
			var paper: int = kept[SpectrumAttributeView.PAPER]
			if paper < 0:
				paper = 0 if ink < 0 or ink & 7 != 0 else 7
			if ink < 0:
				ink = 0 if paper & 7 != 0 else 7
			var attribute: int = (ink & 7) | (paper & 7) << 3
			if kept[SpectrumAttributeView.BRIGHT] == 1:
				attribute |= BRIGHT_BIT
			if kept[SpectrumAttributeView.FLASH] == 1:
				attribute |= FLASH_BIT
			bytes[BITMAP_SIZE + row * COLUMNS + column] = attribute
			for y: int in range(place.position.y, place.end.y):
				var bits: int = 0
				for x: int in CELL:
					if SpectrumAttributeView.is_ink(shown.index_at(place.position.x + x, y), ink, paper):
						bits |= 0x80 >> x
				bytes[bitmap_address(y, column)] = bits
	return bytes


func can_read() -> bool:
	return true


func recognizes(_bytes: PackedByteArray, file_extension: String) -> bool:
	return file_extension == extension


func read(bytes: PackedByteArray) -> TargetImport:
	if bytes.size() != FILE_SIZE:
		return TargetImport.failure("A .scr screen is 6,912 bytes; this file has %d." % bytes.size())
	var size: Vector2i = ZxSpectrumProfile.SCREEN_SIZE
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	var cells: TargetCells = TargetCells.make(size, Vector2i(CELL, CELL), 2)
	for row: int in ROWS:
		for column: int in COLUMNS:
			var attribute: int = bytes[BITMAP_SIZE + row * COLUMNS + column]
			var bright: int = 8 if attribute & BRIGHT_BIT != 0 else 0
			var ink: int = (attribute & 7) + bright
			var paper: int = (attribute >> 3 & 7) + bright
			var number: int = row * COLUMNS + column
			cells.set_colors(number, PackedInt32Array([ink, paper]))
			cells.set_flags(number, TargetCells.FLAG_FLASH if attribute & FLASH_BIT != 0 else 0)
			for y: int in range(row * CELL, row * CELL + CELL):
				var bits: int = bytes[bitmap_address(y, column)]
				for x: int in CELL:
					var at: int = (y * size.x + column * CELL + x) * 2
					data[at] = ink if bits & (0x80 >> x) != 0 else paper
					data[at + 1] = IndexImage.OPAQUE
	var picture: Image = Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data)
	return TargetImport.of(&"screen", &"screen", picture, cells)
