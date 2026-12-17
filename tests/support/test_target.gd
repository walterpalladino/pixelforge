class_name TestTarget
extends TargetProfile
## A made-up machine for the target framework's tests (M7-01), one mode of each
## kind the real machines need:
## - "cells": 32×16, 4 fixed colours, 2 colours per 8×8 cell (like the ZX Spectrum);
## - "planes": PAL 32×24 or NTSC 32×20, 8 entries at 4 bits per channel, entries
##   4-7 made from 0-3 at half brightness (like Amiga Extra Half-Brite);
## - "multi": 16×16, 3 colours per 4×8 cell besides a free background (like C64
##   multicolour).
## Its "raw" exporter writes the cells mode as one byte per pixel. Attribute views
## (M7-05): "cells" has the cell colours and a per-pixel "Index" view (each
## pixel's index in grey, like a bitplane view); "multi" has the cell colours.

const ID: StringName = &"test_machine"
const FIXED: Array[Color] = [Color.BLACK, Color.RED, Color.GREEN, Color.WHITE]


## Planes: entries 4-7 are 0-3 at half brightness, halved in 4 bits per channel
## as the hardware does it.
class HalfBriteMode:
	extends TargetMode

	func _init() -> void:
		super(&"planes", "Planes", [TargetScreen.new(&"pal", "PAL", Vector2i(32, 24), 1.07),
			TargetScreen.new(&"ntsc", "NTSC", Vector2i(32, 20), 0.83)] as Array[TargetScreen])
		colors = 8
		bit_depth = 4
		rules.append(IndexLimitRule.new(8))

	func derive(colors_in: PackedColorArray) -> PackedColorArray:
		var made: PackedColorArray = colors_in.duplicate()
		for at: int in range(4, mini(8, made.size())):
			made[at] = half(made[at - 4])
		return made

	static func half(color: Color) -> Color:
		return Color8((roundi(color.r * 15.0) >> 1) * 17, (roundi(color.g * 15.0) >> 1) * 17,
			(roundi(color.b * 15.0) >> 1) * 17)


## Each pixel's index, drawn in grey (index × 85): a view per pixel.
class IndexView:
	extends AttributeView

	func _init() -> void:
		super(&"index", "Index")

	func fields() -> Array[AttributeField]:
		return [AttributeField.new(&"index", "Index", AttributeField.Kind.NUMBER, 3)]

	func values(picture: Image, background: int, pixel: Vector2i) -> PackedInt32Array:
		return PackedInt32Array([TargetRule.index_at(picture.get_data(), picture.get_width(), pixel.x, pixel.y, background)])

	func render(picture: Image, background: int, _colors: PackedColorArray, area: Rect2i, into: Image) -> void:
		var data: PackedByteArray = picture.get_data()
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				var level: int = mini(255, 85 * TargetRule.index_at(data, picture.get_width(), x, y, background))
				into.set_pixel(x, y, Color8(level, level, level))


## One byte per pixel, for the cells mode.
class RawExporter:
	extends TargetExporter

	func _init() -> void:
		super(&"raw", "Raw bytes", "raw", [&"cells"] as Array[StringName])

	func problems(picture: IndexedPicture, _mode: TargetMode) -> PackedStringArray:
		if picture.size != Vector2i(32, 16):
			return PackedStringArray(["Raw pictures are 32×16."])
		return PackedStringArray()

	func write(picture: IndexedPicture, _mode: TargetMode) -> PackedByteArray:
		return picture.indices()


func _init() -> void:
	super(ID, "Test Machine")
	var cells: TargetMode = TargetMode.new(&"cells", "Cells",
		[TargetScreen.new(&"screen", "Screen", Vector2i(32, 16))] as Array[TargetScreen])
	cells.colors = 4
	cells.fixed_palette = Palette.new(PackedColorArray(FIXED), "Test colours")
	var cell_rule: CellColorsRule = CellColorsRule.new(Vector2i(8, 8), 2)
	cells.rules.append(cell_rule)
	cells.attribute_views.append(CellColorsView.of(cell_rule))
	cells.attribute_views.append(IndexView.new())
	modes.append(cells)
	modes.append(HalfBriteMode.new())
	var multi: TargetMode = TargetMode.new(&"multi", "Multi",
		[TargetScreen.new(&"screen", "Screen", Vector2i(16, 16), 2.0)] as Array[TargetScreen])
	multi.colors = 16
	var multi_rule: CellColorsRule = CellColorsRule.new(Vector2i(4, 8), 3, true)
	multi.rules.append(multi_rule)
	multi.attribute_views.append(CellColorsView.of(multi_rule))
	modes.append(multi)
	exporters.append(RawExporter.new())
