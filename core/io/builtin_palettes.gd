class_name BuiltinPalettes
extends RefCounted
## The palettes that ship with PixelForge, read from `res://assets/palettes/*.hex`.
##
## Palettes of fixed hardware start locked, so an image made for the machine keeps
## to its colours; the others (DawnBringer and the VGA default, which programs
## replaced) start unlocked. The C64 comes in two measured versions of the same 16
## colours, Pepto and Colodore: each document picks one, and swapping between them
## keeps every index.

const FOLDER: String = "res://assets/palettes/"


class Entry:
	extends RefCounted
	var id: StringName
	var label: String
	var file: String
	var bit_depth: int
	var locked: bool

	func _init(entry_id: StringName, entry_label: String, entry_file: String, bits: int, is_locked: bool) -> void:
		id = entry_id
		label = entry_label
		file = entry_file
		bit_depth = bits
		locked = is_locked


static var _colors: Dictionary[StringName, PackedColorArray] = {}


## Every built-in palette, in menu order.
static func all() -> Array[Entry]:
	return [
		Entry.new(&"game_boy", "Game Boy", "game_boy.hex", 8, true),
		Entry.new(&"cga_mode4_p1_high", "CGA mode 4, palette 1 high", "cga_mode4_palette1_high.hex", 8, true),
		Entry.new(&"cga_mode4_p0_high", "CGA mode 4, palette 0 high", "cga_mode4_palette0_high.hex", 8, true),
		Entry.new(&"zx_spectrum", "ZX Spectrum", "zx_spectrum.hex", 8, true),
		Entry.new(&"c64_pepto", "C64 (Pepto)", "c64_pepto.hex", 8, true),
		Entry.new(&"c64_colodore", "C64 (Colodore)", "c64_colodore.hex", 8, true),
		Entry.new(&"ega", "EGA default", "ega.hex", 6, true),
		Entry.new(&"pico8", "PICO-8", "pico8.hex", 8, true),
		Entry.new(&"db16", "DawnBringer 16", "db16.hex", 8, false),
		Entry.new(&"db32", "DawnBringer 32", "db32.hex", 8, false),
		Entry.new(&"amstrad_cpc", "Amstrad CPC", "amstrad_cpc.hex", 8, true),
		Entry.new(&"nes", "NES", "nes.hex", 8, true),
		Entry.new(&"vga_mode13h", "VGA mode 13h default", "vga_mode13h.hex", 6, false),
	]


## The entry with this id, or null.
static func find(palette_id: StringName) -> Entry:
	for entry: Entry in all():
		if entry.id == palette_id:
			return entry
	return null


## A new palette from the entry with this id, or null when there is none or its
## file cannot be read.
static func make(palette_id: StringName) -> Palette:
	var entry: Entry = find(palette_id)
	if entry == null:
		return null
	if not _colors.has(palette_id):
		var colors: PackedColorArray = HexPalette.read(FOLDER + entry.file)
		if colors.size() < Palette.MIN_SIZE or colors.size() > Palette.MAX_SIZE:
			push_error("Built-in palette %s cannot be read" % entry.file)
			return null
		_colors[palette_id] = colors
	var palette: Palette = Palette.new(_colors[palette_id], entry.label)
	palette.bit_depth = entry.bit_depth
	palette.locked = entry.locked
	return palette


## The id of the palette that suits a canvas preset, or an empty id for none.
static func for_preset(preset_id: StringName) -> StringName:
	match preset_id:
		&"c64_multicolor", &"c64_hires":
			return &"c64_pepto"
		&"zx_spectrum":
			return &"zx_spectrum"
		&"vga_13h":
			return &"vga_mode13h"
		&"ega_hires", &"vga":
			return &"ega"
	return &""

