class_name Palette
extends Resource
## The colours of a document. Every pixel is an index into a palette; the palette
## is the only source of colour. Emits `changed` after every edit.
##
## Colours are kept opaque and exact to 8 bits per channel. Edits snap to the
## palette's bit depth (for example 4 bits for Amiga OCS, 6 for VGA). A locked
## palette refuses every edit, so an image made for a fixed platform palette stays
## valid.

const MIN_SIZE: int = 2
const MAX_SIZE: int = 256
## 2 bits: Amiga ECS Super-HiRes (64 colours); 3: 512-colour machines; 4: Amiga
## OCS; 6: VGA; 8: full.
const BIT_DEPTHS: Array[int] = [2, 3, 4, 6, 8]
const DEFAULT_BIT_DEPTH: int = 8

var name: String = "Palette":
	set(value):
		if value != name:
			name = value
			emit_changed()
var locked: bool = false:
	set(value):
		if value != locked:
			locked = value
			emit_changed()
## Bits per channel that edits snap to. Changing it does not alter existing colours.
var bit_depth: int = DEFAULT_BIT_DEPTH:
	set(value):
		if not BIT_DEPTHS.has(value):
			push_error("Unsupported palette bit depth %d" % value)
		elif value != bit_depth:
			bit_depth = value
			emit_changed()

var _colors: PackedColorArray = PackedColorArray()


func _init(colors: PackedColorArray = PackedColorArray([Color.BLACK, Color.WHITE]),
		palette_name: String = "Palette") -> void:
	name = palette_name
	_colors = _fitted(colors, DEFAULT_BIT_DEPTH)


## `count` greys from black to white.
static func grayscale(count: int, palette_name: String = "Greys") -> Palette:
	var total: int = clampi(count, MIN_SIZE, MAX_SIZE)
	var colors: PackedColorArray = PackedColorArray()
	for at: int in total:
		var level: int = roundi(at * 255.0 / (total - 1))
		colors.append(Color8(level, level, level))
	return Palette.new(colors, palette_name)


## The colour with each channel reduced to `bits` bits, then widened back to 8 bits
## the way the hardware does (so 4-bit 0xF becomes 0xFF).
static func snap(color: Color, bits: int) -> Color:
	var levels: float = float((1 << bits) - 1)
	return Color8(_snap_channel(color.r, levels), _snap_channel(color.g, levels), _snap_channel(color.b, levels))


func size() -> int:
	return _colors.size()


func get_color(index: int) -> Color:
	return _colors[index]


## A copy of every colour.
func get_colors() -> PackedColorArray:
	return _colors.duplicate()


## Whether the colour was set. Refused when locked or out of range.
func set_color(index: int, color: Color) -> bool:
	if locked or index < 0 or index >= _colors.size():
		return false
	var snapped_color: Color = snap(color, bit_depth)
	if snapped_color != _colors[index]:
		_colors[index] = snapped_color
		emit_changed()
	return true


## Replaces every colour. Refused when locked or the count is out of range.
func set_colors(colors: PackedColorArray) -> bool:
	if locked or colors.size() < MIN_SIZE or colors.size() > MAX_SIZE:
		return false
	var fitted: PackedColorArray = _fitted(colors, bit_depth)
	if fitted != _colors:
		_colors = fitted
		emit_changed()
	return true


## Changes the number of entries. New entries are black. Refused when locked.
func resize(count: int) -> bool:
	if locked or count < MIN_SIZE or count > MAX_SIZE:
		return false
	if count != _colors.size():
		var old_size: int = _colors.size()
		_colors.resize(count)
		for at: int in range(old_size, count):
			_colors[at] = Color.BLACK
		emit_changed()
	return true


func clone() -> Palette:
	var copy: Palette = Palette.new(_colors, name)
	copy.bit_depth = bit_depth
	copy.locked = locked
	return copy


func equals(other: Palette) -> bool:
	return other != null and name == other.name and locked == other.locked \
		and bit_depth == other.bit_depth and _colors == other._colors


static func _snap_channel(value: float, levels: float) -> int:
	return roundi(roundf(clampf(value, 0.0, 1.0) * levels) * 255.0 / levels)


## Opaque, snapped colours, padded or cut to the allowed size.
static func _fitted(colors: PackedColorArray, bits: int) -> PackedColorArray:
	var result: PackedColorArray = PackedColorArray()
	for at: int in mini(colors.size(), MAX_SIZE):
		result.append(snap(colors[at], bits))
	while result.size() < MIN_SIZE:
		result.append(Color.BLACK)
	return result
