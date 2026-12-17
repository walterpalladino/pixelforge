class_name TargetRule
extends RefCounted
## One limit a target mode puts on the picture, such as "2 colours in each 8×8
## cell" or "only the first 32 entries". Machines add their own rules by extending
## this class (or CellRule for limits per cell).
##
## Rules check the picture as it will be exported: the visible pixel layers
## stacked, as stored (cycling off), one RG8 picture of index and coverage (see
## TargetCheck.picture_of()). A clear pixel shows the document's background index.
##
## A rule is checked by "places": the smallest pieces that are right or wrong as a
## whole. For cell rules a place is a cell; for a rule where each pixel depends on
## the pixels to its left (Amiga HAM), a place runs to the end of the row.

## As the user sees it ("Colours per cell").
var name: String = ""


## The area to check so that every place touching `area` is checked whole. The
## default keeps the area (each pixel is its own place), within the picture.
func places(area: Rect2i, picture_size: Vector2i) -> Rect2i:
	return area.intersection(Rect2i(Vector2i.ZERO, picture_size))


## The places in `area` that break the rule. `area` holds whole places (see
## places()); `background` is the index clear pixels show.
func check(_picture: Image, _background: int, _area: Rect2i) -> Array[TargetClash]:
	return []


## The index shown at `x`, `y` of picture bytes `data` (RG8, `width` wide).
static func index_at(data: PackedByteArray, width: int, x: int, y: int, background: int) -> int:
	var at: int = (y * width + x) * 2
	return data[at] if data[at + 1] != 0 else background
