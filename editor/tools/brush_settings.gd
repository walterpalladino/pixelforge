class_name BrushSettings
extends RefCounted
## The brush the drawing tools share: Pencil and Line paint with it, and Box and
## Ellipse take its size as their line width. The Eraser has its own.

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
## Removes L-shaped corners from 1-pixel freehand strokes.
var pixel_perfect: bool = false:
	set(value):
		if value != pixel_perfect:
			pixel_perfect = value
			changed.emit()


func density_fraction() -> float:
	return density / 100.0
