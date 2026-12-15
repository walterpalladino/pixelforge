class_name BrushSettings
extends RefCounted
## The brush the drawing tools share: Pencil and Line paint with it, and Box and
## Ellipse take its size as their line width. The Eraser has its own.
##
## With the CUSTOM shape and a stamp set, Pencil and Line paint the stamp and Box
## and Ellipse stamp it along their outlines; without a stamp CUSTOM paints as
## a square.

## OWN paints a custom stamp in its own indices; BUTTON paints its opaque pixels
## with the button's index (and the style's dither or spray).
enum Colors { OWN, BUTTON }

const COLOR_NAMES: PackedStringArray = ["Own colours", "Button's index"]

signal changed

var size: int = 1:
	set(value):
		var clamped: int = clampi(value, Brush.MIN_SIZE, Brush.MAX_SIZE)
		if clamped != size:
			size = clamped
			changed.emit()
var shape: Brush.Shape = Brush.Shape.SQUARE:
	set(value):
		if value != shape:
			shape = value
			changed.emit()
var style: Dither.Style = Dither.Style.SOLID:
	set(value):
		if value != style:
			style = value
			changed.emit()
## Share of primary pixels in Bayer dithers, and of painted pixels in spray, in percent.
var density: int = 50:
	set(value):
		var clamped: int = clampi(value, 0, 100)
		if clamped != density:
			density = clamped
			changed.emit()
## The captured brush, or null.
var custom: BrushStamp = null:
	set(value):
		if value != custom:
			custom = value
			changed.emit()
var colors: Colors = Colors.OWN:
	set(value):
		if value != colors:
			colors = value
			changed.emit()
## Removes L-shaped corners from 1-pixel freehand strokes.
var pixel_perfect: bool = false:
	set(value):
		if value != pixel_perfect:
			pixel_perfect = value
			changed.emit()


## Whether tools paint the custom stamp.
func uses_custom() -> bool:
	return shape == Brush.Shape.CUSTOM and custom != null


## The outline the canvas shows under the pointer: the stamp's or the shape's.
func outline() -> PackedVector2Array:
	return custom.outline() if uses_custom() else Brush.outline(shape, size)


func density_fraction() -> float:
	return density / 100.0
