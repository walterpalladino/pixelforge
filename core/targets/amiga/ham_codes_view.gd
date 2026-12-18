class_name HamCodesView
extends AttributeView
## The HAM6 code of each pixel (M7-20), as the ILBM stores it (HamRule.
## encode_row()): base colours white, pixels changing red, green or blue in that
## colour, pixels breaking HAM black. The status bar says "Base 5", "Red 7
## (code 39)" or "Breaks HAM". Not paintable.

const BASE: Color = Color.WHITE
const RED: Color = Color8(230, 40, 40)
const GREEN: Color = Color8(40, 200, 60)
const BLUE: Color = Color8(60, 110, 255)
const BROKEN: Color = Color.BLACK
## By the code's top two bits: base, blue, red, green.
const KINDS: PackedColorArray = [BASE, BLUE, RED, GREEN]
const CHANNEL_NAMES: PackedStringArray = ["Blue", "Red", "Green"]


func _init() -> void:
	super(&"ham_codes", "HAM Codes")


func fields() -> Array[AttributeField]:
	return [AttributeField.new(&"code", "Code", AttributeField.Kind.NUMBER, 63)]


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	return PackedInt32Array([_codes(shown, pixel.y, pixel.x + 1)[pixel.x]])


func describe(shown: AttributePicture, pixel: Vector2i) -> String:
	var code: int = values(shown, pixel)[0]
	if code < 0:
		return "Breaks HAM"
	if code < HamRule.BASES:
		return "Base %d" % code
	var channel: String = CHANNEL_NAMES[(code >> 4) - 1]
	return "%s %d (code %d)" % [channel, code & 15, code]


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	for y: int in range(area.position.y, area.end.y):
		var codes: PackedInt32Array = _codes(shown, y, area.end.x)
		for x: int in range(area.position.x, area.end.x):
			var code: int = codes[x]
			var color: Color = BROKEN
			if code >= 0:
				color = KINDS[code >> 4]
			into.set_pixel(x, y, color)


## The codes of row `y` up to (not including) `end`.
func _codes(shown: AttributePicture, y: int, end: int) -> PackedInt32Array:
	var indices: PackedInt32Array = PackedInt32Array()
	for x: int in end:
		indices.append(shown.index_at(x, y))
	return HamRule.encode_row(indices, HamRule.Lookup.new(shown.colors))
