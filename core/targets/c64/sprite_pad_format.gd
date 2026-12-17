class_name SpritePadFormat
extends TargetExporter
## SpritePad sprite files (M7-12), the usual C64 sprite editor's. Writes the
## SpritePad 1.8 layout, 3 + 64 × n bytes: the background colour ($D021),
## multicolour 1 ($D025) and multicolour 2 ($D026), then n sprites of 64 bytes.
## Reads that layout and the later ones that start "SPD" (versions 1 to 5: only
## the sprites and colours are read; tiles and animations are left out).
##
## A sprite is 63 bytes, 21 rows of 3, the leftmost pixel in bit 7, then one byte
## of attributes: the sprite's own colour in bits 0-3 and bit 7 set for
## multicolour. Hires: 1 shows the sprite's colour, 0 is transparent. Multicolour,
## two bits per double-wide pixel: 00 transparent, 01 multicolour 1, 10 the
## sprite's colour, 11 multicolour 2.
##
## Sprites go left to right, then down, 8 to a row of the sheet; trailing sprites
## that are all transparent are left out (one is always written). Reading keeps
## every sprite's colours (TargetCells: the sprite colour, then the
## multicolours) and the background, so writing again gives the same bytes,
## except: the attribute byte's bits 4-6 (overlay, expansion) are not kept; a
## hires sheet writes multicolours 1 and 2 as black; and where a colour sits in
## two places, or a place holds the background colour, no pixel can tell them
## apart.
##
## Layouts after 1.8 from SpritePad's samples as laamella-gad/batchpad documents
## them (SpritePad's own notes were not at hand): V1 has a 9-byte header ("SPD",
## version, sprite count, animation count, background, multicolour 1 and 2), V2
## and V3 16 bytes (sprite count a 16-bit word at 5, colours at 13-15), V4 and V5
## 20 bytes.

const SPRITE_BYTES: int = 64
const DATA_BYTES: int = 63
const MULTICOLOR_FLAG: int = 0x80
## SpritePad 1.8: background, multicolour 1, multicolour 2.
const OLD_HEADER: int = 3
const MAGIC: String = "SPD"
const EXTENSIONS: PackedStringArray = ["spd", "spr"]
## The bit pair of each slot of the Sprite Colours view: the sprite colour,
## multicolour 1, multicolour 2.
const PAIRS: PackedInt32Array = [2, 1, 3]


func _init() -> void:
	super(&"spritepad", "SpritePad", "spd", [C64Profile.SPRITE_HIRES, C64Profile.SPRITE_MULTICOLOR] as Array[StringName])


func problems(shown: AttributePicture, mode: TargetMode) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var sheet: bool = false
	for screen: TargetScreen in mode.screens:
		sheet = sheet or screen.size == shown.size
	if not writes_mode(mode.id) or not sheet:
		found.append("%s files hold C64 sprites: the picture is not a sheet of them." % name)
		return found
	if shown.background > 15:
		found.append("The background colour is entry %d; the C64 has 16 colours." % shown.background)
	var broken: int = 0
	for rule: TargetRule in mode.rules:
		broken += rule.check(shown.picture, shown.background, Rect2i(Vector2i.ZERO, shown.size)).size()
	if broken > 0:
		found.append("%s the C64's limits: Image > Fix Clashes mends them." %
			("1 sprite breaks" if broken == 1 else "%d sprites break" % broken))
	return found


func write(shown: AttributePicture, mode: TargetMode) -> PackedByteArray:
	var view: CellSlotsView = view_of(mode)
	var shared: PackedInt32Array = view.shared_of(shown)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.append(shown.background & 15)
	for at: int in 2:
		bytes.append(maxi(shared[at], 0) & 15 if at < shared.size() else 0)
	bytes.append_array(sprites(shown, mode, view, shared))
	return bytes


## The sprites' 64-byte blocks, trailing transparent ones left out.
static func sprites(shown: AttributePicture, mode: TargetMode, view: CellSlotsView,
		shared: PackedInt32Array) -> PackedByteArray:
	var sprite: Vector2i = mode.attribute_cell
	var multicolor: bool = mode.id == C64Profile.SPRITE_MULTICOLOR
	var across: int = maxi(1, floori(float(shown.size.x) / sprite.x))
	var count: int = across * maxi(1, floori(float(shown.size.y) / sprite.y))
	var used: int = 1
	for number: int in count:
		var place: Rect2i = Rect2i(Vector2i(number % across, floori(float(number) / across)) * sprite, sprite)
		var counts: PackedInt32Array = shown.counts_in(place)
		if counts[shown.background] < place.get_area():
			used = number + 1
	var bytes: PackedByteArray = PackedByteArray()
	for number: int in used:
		var place: Rect2i = Rect2i(Vector2i(number % across, floori(float(number) / across)) * sprite, sprite)
		var slots: PackedInt32Array = view.slots_of(shown, place, shared)
		for y: int in sprite.y:
			for column: int in 3:
				var bits: int = 0
				if multicolor:
					for x: int in 4:
						var slot: int = view.slot_for(shown.index_at(place.position.x + column * 4 + x, place.position.y + y),
							slots, shown.background)
						if slot >= 0:
							bits |= PAIRS[slot] << (6 - x * 2)
				else:
					for x: int in 8:
						if view.slot_for(shown.index_at(place.position.x + column * 8 + x, place.position.y + y), slots,
								shown.background) >= 0:
							bits |= 0x80 >> x
				bytes.append(bits)
		bytes.append((maxi(slots[0], 0) & 15) | (MULTICOLOR_FLAG if multicolor else 0))
	return bytes


func can_read() -> bool:
	return true


func recognizes(bytes: PackedByteArray, file_extension: String) -> bool:
	if not EXTENSIONS.has(file_extension):
		return false
	return _has_magic(bytes) or (bytes.size() >= OLD_HEADER + SPRITE_BYTES and (bytes.size() - OLD_HEADER) % SPRITE_BYTES == 0)


func read(bytes: PackedByteArray) -> TargetImport:
	var start: int = OLD_HEADER
	var colours_at: int = 0
	var count: int = floori(float(bytes.size() - OLD_HEADER) / SPRITE_BYTES)
	if _has_magic(bytes):
		if bytes.size() < 4:
			return TargetImport.failure("This SpritePad file is cut short.")
		var version: int = bytes[3]
		match version:
			1:
				start = 9
				colours_at = 6
				if bytes.size() < start:
					return TargetImport.failure("This SpritePad file is cut short.")
				count = _v1_count(bytes)
			2, 3, 4, 5:
				start = 16 if version < 4 else 20
				colours_at = 13
				if bytes.size() < start:
					return TargetImport.failure("This SpritePad file is cut short.")
				count = bytes[5] | bytes[6] << 8
			_:
				return TargetImport.failure("SpritePad files of version %d are not known." % version)
	elif bytes.size() < OLD_HEADER:
		return TargetImport.failure("This SpritePad file is cut short.")
	count = mini(count, floori(float(bytes.size() - start) / SPRITE_BYTES))
	if count <= 0:
		return TargetImport.failure("This SpritePad file holds no sprites.")
	var warnings: Array[String] = []
	var largest: int = C64Profile.SHEETS[C64Profile.SHEETS.size() - 1]
	if count > largest:
		warnings.append("The file has %d sprites; the first %d were read." % [count, largest])
		count = largest
	var multicolor: int = 0
	for number: int in count:
		if bytes[start + number * SPRITE_BYTES + DATA_BYTES] & MULTICOLOR_FLAG:
			multicolor += 1
	var is_multicolor: bool = multicolor > 0
	if is_multicolor and multicolor < count:
		warnings.append("%d hires sprites were read as multicolour ones." % (count - multicolor))
	var sheet: int = largest
	for sheet_count: int in C64Profile.SHEETS:
		if sheet_count >= count:
			sheet = sheet_count
			break
	var sprite: Vector2i = C64Profile.MULTICOLOR_SPRITE if is_multicolor else C64Profile.SPRITE
	var size: Vector2i = C64Profile.sheet_size(sprite, sheet)
	var across: int = floori(float(size.x) / sprite.x)
	var background: int = bytes[colours_at] & 15
	var shared: PackedInt32Array = PackedInt32Array([bytes[colours_at + 1] & 15, bytes[colours_at + 2] & 15])
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	var cells: TargetCells = TargetCells.make(size, sprite, 3 if is_multicolor else 1)
	for number: int in count:
		var at: int = start + number * SPRITE_BYTES
		var own: int = bytes[at + DATA_BYTES] & 15
		var origin: Vector2i = Vector2i(number % across, floori(float(number) / across)) * sprite
		# By bit pair: transparent, multicolour 1, the sprite's colour, multicolour 2.
		var by_pair: PackedInt32Array = PackedInt32Array([-1, shared[0], own, shared[1]])
		cells.set_colors(cells.cell_at(origin),
			PackedInt32Array([own, shared[0], shared[1]]) if is_multicolor else PackedInt32Array([own]))
		for y: int in sprite.y:
			for column: int in 3:
				var bits: int = bytes[at + y * 3 + column]
				if is_multicolor:
					for x: int in 4:
						var index: int = by_pair[bits >> (6 - x * 2) & 3]
						if index >= 0:
							_put(data, size, origin + Vector2i(column * 4 + x, y), index)
				else:
					for x: int in 8:
						if bits & (0x80 >> x):
							_put(data, size, origin + Vector2i(column * 8 + x, y), own)
	var picture: Image = Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data)
	var read: TargetImport = TargetImport.of(C64Profile.SPRITE_MULTICOLOR if is_multicolor else C64Profile.SPRITE_HIRES,
		C64Profile.sheet_id(sheet), picture, cells)
	read.background = background
	read.warnings = warnings
	return read


## The mode's Sprite Colour(s) view.
static func view_of(mode: TargetMode) -> CellSlotsView:
	for view: AttributeView in mode.attribute_views:
		if view is CellSlotsView:
			return view as CellSlotsView
	return CellSlotsView.new(&"sprite_colour", "Sprite Colour", mode.attribute_cell, PackedStringArray(["Sprite colour"]))


static func _has_magic(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 3 and bytes.slice(0, 3).get_string_from_ascii() == MAGIC


## V1 keeps the sprite count in one byte, which may be the count or one less: the
## one that leaves room for the animations' 4 bytes each is taken.
static func _v1_count(bytes: PackedByteArray) -> int:
	var room: int = bytes.size() - 9
	for count: int in PackedInt32Array([bytes[4] + 1, bytes[4]]):
		var rest: int = room - count * SPRITE_BYTES
		if rest == 0 or rest == bytes[5] * 4 or rest == (bytes[5] + 1) * 4:
			return count
	return mini(bytes[4] + 1, floori(float(room) / SPRITE_BYTES))


static func _put(data: PackedByteArray, size: Vector2i, pixel: Vector2i, index: int) -> void:
	var at: int = (pixel.y * size.x + pixel.x) * 2
	data[at] = index
	data[at + 1] = IndexImage.OPAQUE
