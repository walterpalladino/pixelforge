class_name ArtStudioFormat
extends TargetExporter
## OCP Art Studio's hires pictures (M7-10), a common C64 hires bitmap file: the
## load address $2000 (2 bytes, low first), the 8,000-byte bitmap, the 1,000
## bytes of screen RAM, then the border colour and padding to 9,009 bytes.
##
## The bitmap goes cell by cell, 8 bytes per 8×8 cell (one per row, bit 7 the
## leftmost pixel), cells row by row, 40 to a row. A 1 shows the cell's
## foreground, the screen RAM byte's upper nibble; a 0 its background, the lower
## nibble. Colours are the palette's entries 0-15.
##
## Writing takes each cell's colours from the Screen RAM view (kept colours first,
## so a cell all background keeps its foreground); a cell with no foreground
## takes black, or white on black. The border byte holds the document's
## background colour. Reading takes any file of at least 9,002 bytes with the
## load address $2000 and keeps every cell's colours, so writing again gives the
## same bitmap and screen RAM (except the bitmap of a cell whose two colours are
## the same).

const LOAD_ADDRESS: int = 0x2000
const BITMAP_SIZE: int = 8000
const SCREEN_SIZE: int = 1000
## Load address, bitmap and screen RAM: what a file must hold.
const SMALLEST: int = 2 + BITMAP_SIZE + SCREEN_SIZE
const FILE_SIZE: int = 9009
const BORDER_AT: int = SMALLEST
const COLUMNS: int = 40
const ROWS: int = 25
const EXTENSIONS: PackedStringArray = ["art", "aas", "hpi"]


func _init() -> void:
	super(&"art_studio", "Art Studio hires", "art", [&"hires"] as Array[StringName])


## Where cell (`column`, `row`)'s line `line` sits in the file.
static func bitmap_address(column: int, row: int, line: int) -> int:
	return 2 + (row * COLUMNS + column) * 8 + line


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if shown.size != C64Profile.HIRES_SIZE:
		found.append("An Art Studio picture is %d×%d; the picture is %d×%d." % [C64Profile.HIRES_SIZE.x,
			C64Profile.HIRES_SIZE.y, shown.size.x, shown.size.y])
		return found
	var broken: int = 0
	for rule: TargetRule in mode.rules:
		broken += rule.check(shown.picture, shown.background, Rect2i(Vector2i.ZERO, shown.size)).size()
	if broken > 0:
		found.append("%s the C64's limits: Image > Fix Clashes mends them." %
			("1 cell breaks" if broken == 1 else "%d cells break" % broken))
	return found


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(FILE_SIZE)
	bytes[0] = LOAD_ADDRESS & 0xFF
	bytes[1] = LOAD_ADDRESS >> 8
	var view: CellPairView = _view(mode)
	for row: int in ROWS:
		for column: int in COLUMNS:
			var place: Rect2i = Rect2i(Vector2i(column, row) * C64Profile.CELL, C64Profile.CELL)
			var pair: PackedInt32Array = view.pair_of(shown, place)
			var foreground: int = pair[CellPairView.FIRST]
			var background: int = pair[CellPairView.SECOND]
			if background < 0:
				background = 0 if foreground != 0 else 1
			if foreground < 0:
				foreground = 0 if background != 0 else 1
			bytes[2 + BITMAP_SIZE + row * COLUMNS + column] = (foreground & 15) << 4 | background & 15
			for line: int in 8:
				var bits: int = 0
				for x: int in 8:
					if view.is_first(shown.index_at(place.position.x + x, place.position.y + line), foreground, background):
						bits |= 0x80 >> x
				bytes[bitmap_address(column, row, line)] = bits
	bytes[BORDER_AT] = shown.background & 15
	return bytes


func can_read() -> bool:
	return true


func recognizes(bytes: PackedByteArray, file_extension: String) -> bool:
	return EXTENSIONS.has(file_extension) and bytes.size() >= 2 and bytes[0] | bytes[1] << 8 == LOAD_ADDRESS


func read(bytes: PackedByteArray) -> TargetImport:
	if bytes.size() < SMALLEST:
		return TargetImport.failure("An Art Studio picture holds at least %d bytes; this file has %d." %
			[SMALLEST, bytes.size()])
	if bytes[0] | bytes[1] << 8 != LOAD_ADDRESS:
		return TargetImport.failure("This is not an Art Studio picture: it does not load at $2000.")
	var size: Vector2i = C64Profile.HIRES_SIZE
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	var cells: TargetCells = TargetCells.make(size, C64Profile.CELL, 2)
	for row: int in ROWS:
		for column: int in COLUMNS:
			var colours: int = bytes[2 + BITMAP_SIZE + row * COLUMNS + column]
			var foreground: int = colours >> 4
			var background: int = colours & 15
			cells.set_colors(row * COLUMNS + column, PackedInt32Array([foreground, background]))
			for line: int in 8:
				var bits: int = bytes[bitmap_address(column, row, line)]
				var y: int = row * 8 + line
				for x: int in 8:
					var at: int = (y * size.x + column * 8 + x) * 2
					data[at] = foreground if bits & (0x80 >> x) != 0 else background
					data[at + 1] = IndexImage.OPAQUE
	var picture: Image = Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data)
	return TargetImport.of(&"hires", &"screen", picture, cells)


static func _view(mode: TargetMode) -> CellPairView:
	for view: AttributeView in mode.attribute_views:
		if view is CellPairView:
			return view as CellPairView
	return CellPairView.new(&"pair", "Pair", C64Profile.CELL, "Foreground", "Background")
