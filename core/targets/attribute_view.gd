class_name AttributeView
extends RefCounted
## A way of looking at a picture as the machine stores it (M7-05): for each cell,
## the values the hardware keeps (Spectrum ink, paper, BRIGHT and FLASH; C64
## screen and colour RAM), or for each pixel its plane bits (Amiga). Modes list
## theirs in TargetMode.attribute_views; the editor draws one over the canvas,
## says the values under the pointer, and edits them (EditorSession.set_attribute()).
##
## Views read and change the picture as exported (TargetCheck.picture_of(): RG8,
## clear pixels show `background`) and draw in the palette's colours.

var id: StringName
## As the View menu shows it ("Ink & Paper").
var name: String
## The size of one cell; Vector2i.ONE for views per pixel.
var cell: Vector2i = Vector2i.ONE


func _init(view_id: StringName, view_name: String, cell_size: Vector2i = Vector2i.ONE) -> void:
	id = view_id
	name = view_name
	cell = Vector2i(maxi(1, cell_size.x), maxi(1, cell_size.y))


## The values each cell keeps, in order.
func fields() -> Array[AttributeField]:
	return []


## The cell holding `pixel`.
func cell_rect(pixel: Vector2i, picture_size: Vector2i) -> Rect2i:
	var origin: Vector2i = pixel - Vector2i(posmod(pixel.x, cell.x), posmod(pixel.y, cell.y))
	return Rect2i(origin, cell).intersection(Rect2i(Vector2i.ZERO, picture_size))


## `area` grown to whole cells.
func cells_of(area: Rect2i, picture_size: Vector2i) -> Rect2i:
	var clipped: Rect2i = area.intersection(Rect2i(Vector2i.ZERO, picture_size))
	if not clipped.has_area():
		return Rect2i()
	var start: Rect2i = cell_rect(clipped.position, picture_size)
	var end: Rect2i = cell_rect(clipped.end - Vector2i.ONE, picture_size)
	return start.merge(end)


## The values of the cell holding `pixel`, one per field (-1 for none).
func values(_picture: Image, _background: int, _pixel: Vector2i) -> PackedInt32Array:
	return PackedInt32Array()


## The cell's values for the status bar, short ("Colours 1, 0").
func describe(picture: Image, background: int, pixel: Vector2i) -> String:
	var shown: PackedInt32Array = values(picture, background, pixel)
	var parts: PackedStringArray = PackedStringArray()
	var all: Array[AttributeField] = fields()
	for at: int in mini(all.size(), shown.size()):
		parts.append("%s %s" % [all[at].name, "-" if shown[at] < 0 else str(shown[at])])
	return ", ".join(parts)


## Draws the cells in `area` (whole cells) into `into`, an RGBA8 image of the
## picture's size, in `colors`.
func render(_picture: Image, _background: int, _colors: PackedColorArray, _area: Rect2i, _into: Image) -> void:
	pass


## Gives field number `field` of the cell holding `pixel` the value `value`, by
## changing the picture's pixels in that cell (written pixels are opaque).
## Returns whether anything changed; the default cannot edit.
func set_value(_picture: Image, _background: int, _pixel: Vector2i, _field: int, _value: int) -> bool:
	return false


## Whether set_value() can change field number `field`.
func can_edit(_field: int) -> bool:
	return false
