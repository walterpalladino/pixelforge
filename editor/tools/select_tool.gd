class_name SelectTool
extends Tool
## Select by colour (W): a click selects the pixels of the active layer that
## match the clicked one, touching it (contiguous) or anywhere (global). Indices
## up to `tolerance` steps away match too, so a tolerance picks up a whole colour
## ramp or cycle range. Transparent pixels match transparent pixels.
##
## The new region replaces the selection; with Shift it is added, with Alt
## subtracted, with Shift+Alt only the overlap is kept. Either button selects.

const REGION_NAMES: PackedStringArray = ["Contiguous", "Global"]

## 0 is contiguous, 1 global.
var region: int = 0:
	set(value):
		region = clampi(value, 0, 1)
## How many index steps a pixel may differ from the clicked one and still match.
var tolerance: int = 0:
	set(value):
		tolerance = clampi(value, 0, 255)


func _init() -> void:
	id = &"select"
	label = "Select by Colour"
	key = KEY_W


func get_options() -> Array[ToolOption]:
	var options: Array[ToolOption] = [
		ToolOption.choice("Region", self, &"region", REGION_NAMES, FillTool.REGION_ICONS),
		ToolOption.number("Tolerance", self, &"tolerance", 0, 255),
	]
	return options


func takes_alt() -> bool:
	return true


## How the modifier keys combine the new region with the selection.
func operation() -> SelectionMask.Op:
	if shift and alt:
		return SelectionMask.Op.INTERSECT
	if shift:
		return SelectionMask.Op.ADD
	if alt:
		return SelectionMask.Op.SUBTRACT
	return SelectionMask.Op.REPLACE


func press(session: EditorSession, pixel: Vector2i, _button: Tool.Ink) -> void:
	var at: Vector2i = Wrap.point(pixel, session.document.size) if session.tile_mode else pixel
	session.select_by_color(at, region == 0, tolerance, operation())
