class_name Symmetry
extends RefCounted
## Mirrored drawing. HORIZONTAL mirrors left and right across a vertical axis line;
## VERTICAL mirrors top and bottom across a horizontal axis line; BOTH does both,
## giving four copies.
##
## The axis is in document pixels and may sit on a pixel edge (a whole number: 160
## lies between pixels 159 and 160) or through a pixel's middle (159.5 runs
## through pixel 159, which then mirrors onto itself).

enum Mode { NONE, HORIZONTAL, VERTICAL, BOTH }

var mode: Mode = Mode.NONE
var axis: Vector2 = Vector2.ZERO:
	set(value):
		# Only edges and middles make exact pixel mirrors.
		axis = (value * 2.0).round() / 2.0


func _init(symmetry_mode: Mode = Mode.NONE, axis_at: Vector2 = Vector2.ZERO) -> void:
	mode = symmetry_mode
	axis = axis_at


## The axis in the middle of a canvas.
static func centred(symmetry_mode: Mode, canvas: Vector2i) -> Symmetry:
	return Symmetry.new(symmetry_mode, Vector2(canvas) / 2.0)


func is_active() -> bool:
	return mode != Mode.NONE


## The pixel and its mirror images, without repeats, the pixel itself first.
func images(pixel: Vector2i) -> Array[Vector2i]:
	var found: Array[Vector2i] = [pixel]
	var mirrors_x: bool = mode == Mode.HORIZONTAL or mode == Mode.BOTH
	var mirrors_y: bool = mode == Mode.VERTICAL or mode == Mode.BOTH
	var mirrored: Vector2i = Vector2i(mirror_x(pixel.x), mirror_y(pixel.y))
	if mirrors_x:
		_add(found, Vector2i(mirrored.x, pixel.y))
	if mirrors_y:
		_add(found, Vector2i(pixel.x, mirrored.y))
	if mirrors_x and mirrors_y:
		_add(found, mirrored)
	return found


func mirror_x(x: int) -> int:
	return roundi(axis.x * 2.0) - 1 - x


func mirror_y(y: int) -> int:
	return roundi(axis.y * 2.0) - 1 - y


static func _add(found: Array[Vector2i], pixel: Vector2i) -> void:
	if not found.has(pixel):
		found.append(pixel)
