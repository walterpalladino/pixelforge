class_name KoalaFormat
extends TargetExporter
## Koala Painter pictures (M7-11), the C64's usual multicolour bitmap file, 10,003
## bytes: the load address $6000 (2 bytes, low first), the 8,000-byte bitmap,
## 1,000 bytes of screen RAM, 1,000 of colour RAM and the background colour
## ($D021).
##
## The bitmap goes cell by cell, 8 bytes per 4×8 cell (one per row, two bits per
## pixel, the leftmost in bits 7-6), cells row by row, 40 to a row. 00 shows the
## background, 01 the screen RAM byte's upper nibble, 10 its lower nibble, 11 the
## colour RAM's lower nibble.
##
## Writing takes each cell's colours from the Screen & Colour RAM view (kept
## colours first); a slot with no colour writes black. The background is the
## document's background colour. Reading keeps every cell's three colours and
## sets the background, so writing again gives the same bytes (except where a slot
## holds the background colour, or two slots the same one: no pixel can tell
## them apart; and the colour RAM's upper nibbles, which the C64 does not keep).

const LOAD_ADDRESS: int = 0x6000
const BITMAP_SIZE: int = 8000
const SCREEN_SIZE: int = 1000
const SCREEN_AT: int = 2 + BITMAP_SIZE
const COLOUR_AT: int = SCREEN_AT + SCREEN_SIZE
const BACKGROUND_AT: int = COLOUR_AT + SCREEN_SIZE
const FILE_SIZE: int = BACKGROUND_AT + 1
const COLUMNS: int = 40
const ROWS: int = 25
const EXTENSIONS: PackedStringArray = ["koa", "kla"]


func _init() -> void:
	super(&"koala", "Koala Painter", "koa", [&"multicolor"] as Array[StringName])


## Where cell (`column`, `row`)'s line `line` sits in the file.
static func bitmap_address(column: int, row: int, line: int) -> int:
	return 2 + (row * COLUMNS + column) * 8 + line


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if shown.size != C64Profile.MULTICOLOR_SIZE:
		found.append("A Koala picture is %d×%d; the picture is %d×%d." % [C64Profile.MULTICOLOR_SIZE.x,
			C64Profile.MULTICOLOR_SIZE.y, shown.size.x, shown.size.y])
		return found
	if shown.background > 15:
		found.append("The background colour is entry %d; the C64 has 16 colours." % shown.background)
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
	var view: CellSlotsView = _view(mode)
	for row: int in ROWS:
		for column: int in COLUMNS:
			var place: Rect2i = Rect2i(Vector2i(column, row) * C64Profile.MULTICOLOR_CELL, C64Profile.MULTICOLOR_CELL)
			var slots: PackedInt32Array = view.slots_of(shown, place)
			var written: PackedInt32Array = PackedInt32Array()
			for index: int in slots:
				written.append(maxi(index, 0) & 15)
			var at: int = row * COLUMNS + column
			bytes[SCREEN_AT + at] = written[0] << 4 | written[1]
			bytes[COLOUR_AT + at] = written[2]
			for line: int in 8:
				var bits: int = 0
				for x: int in 4:
					var slot: int = view.slot_for(shown.index_at(place.position.x + x, place.position.y + line), slots,
						shown.background)
					bits |= (slot + 1) << (6 - x * 2)
				bytes[bitmap_address(column, row, line)] = bits
	bytes[BACKGROUND_AT] = shown.background & 15
	return bytes


func can_read() -> bool:
	return true


func recognizes(bytes: PackedByteArray, file_extension: String) -> bool:
	return EXTENSIONS.has(file_extension) and bytes.size() >= 2 and bytes[0] | bytes[1] << 8 == LOAD_ADDRESS


func read(bytes: PackedByteArray) -> TargetImport:
	if bytes.size() < FILE_SIZE:
		return TargetImport.failure("A Koala picture is %d bytes; this file has %d." % [FILE_SIZE, bytes.size()])
	if bytes[0] | bytes[1] << 8 != LOAD_ADDRESS:
		return TargetImport.failure("This is not a Koala picture: it does not load at $6000.")
	var size: Vector2i = C64Profile.MULTICOLOR_SIZE
	var background: int = bytes[BACKGROUND_AT] & 15
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	var cells: TargetCells = TargetCells.make(size, C64Profile.MULTICOLOR_CELL, 3)
	for row: int in ROWS:
		for column: int in COLUMNS:
			var at: int = row * COLUMNS + column
			var colours: PackedInt32Array = PackedInt32Array([background, bytes[SCREEN_AT + at] >> 4,
				bytes[SCREEN_AT + at] & 15, bytes[COLOUR_AT + at] & 15])
			cells.set_colors(at, colours.slice(1))
			for line: int in 8:
				var bits: int = bytes[bitmap_address(column, row, line)]
				var y: int = row * 8 + line
				for x: int in 4:
					var offset: int = (y * size.x + column * 4 + x) * 2
					data[offset] = colours[bits >> (6 - x * 2) & 3]
					data[offset + 1] = IndexImage.OPAQUE
	var picture: Image = Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data)
	var read: TargetImport = TargetImport.of(&"multicolor", &"screen", picture, cells)
	read.background = background
	return read


static func _view(mode: TargetMode) -> CellSlotsView:
	for view: AttributeView in mode.attribute_views:
		if view is CellSlotsView:
			return view as CellSlotsView
	return CellSlotsView.new(&"slots", "Slots", C64Profile.MULTICOLOR_CELL,
		PackedStringArray(["Screen hi", "Screen lo", "Colour RAM"]))
