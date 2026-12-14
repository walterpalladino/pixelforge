class_name RangeGradient
extends RefCounted
## A dithered gradient across a run of palette indices, for the Fill tool. Paired
## with a cycle range over the same indices, it makes moving water and skies.
##
## The gradient runs from `from` (first index) to `to` (last index). Linear
## gradients change along that line; radial ones with the distance from `from`,
## reaching the last index at the distance of `to`. Between two indices, a Bayer
## 4×4 pattern anchored to the canvas mixes them, so every index of the run shows
## and nothing outside it is used. `last` may be below `first` for a reversed run.

var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2(1, 0)
var first: int = 0
var last: int = 1
var radial: bool = false


func _init(start: Vector2, end: Vector2, first_index: int, last_index: int, is_radial: bool = false) -> void:
	from = start
	to = end
	first = clampi(first_index, 0, 255)
	last = clampi(last_index, 0, 255)
	radial = is_radial


## How far along the gradient a pixel centre is, from 0 to 1.
func position_at(pixel: Vector2i) -> float:
	var point: Vector2 = Vector2(pixel) + Vector2(0.5, 0.5)
	var axis: Vector2 = to - from
	var length_squared: float = axis.length_squared()
	if length_squared == 0.0:
		return 0.0
	if radial:
		return clampf(point.distance_to(from) / sqrt(length_squared), 0.0, 1.0)
	return clampf((point - from).dot(axis) / length_squared, 0.0, 1.0)


## The palette index at a pixel.
func index_at(pixel: Vector2i) -> int:
	var steps: int = absi(last - first)
	var level: float = position_at(pixel) * steps
	var below: int = floori(level)
	var step: int = below + (1 if level - below > Dither.bayer_4(pixel.x, pixel.y) else 0)
	step = mini(step, steps)
	return first + step if last >= first else first - step
