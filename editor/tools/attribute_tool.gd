class_name AttributeTool
extends Tool
## Paints attributes onto whole cells (M7-08), as the paint programs of the ZX
## Spectrum do: each cell the pointer crosses takes the chosen values of the
## target's attribute view (EditorSession.paint_view()), and its pixels keep their
## shape. On the Spectrum: Ink takes the button's colour (primary for the left
## button), Paper the other one, and Bright and Flash are left, turned off or
## turned on. Each can be left out. One undo step per stroke.
##
## Alt-click picks the cell's ink and paper as the primary and secondary colours.
## Works only with a target that has attributes to paint (greyed out otherwise).

enum Change { KEEP, OFF, ON }

const CHANGE_NAMES: PackedStringArray = ["Keep", "Off", "On"]

## Which values the tool paints.
var paint_ink: bool = true
var paint_paper: bool = true
var bright: int = Change.KEEP
var flash: int = Change.KEEP

var _session: EditorSession = null
var _last: Vector2i = Vector2i.ZERO


func _init() -> void:
	id = &"attribute"
	label = "Attribute"
	key = KEY_A


func press(session: EditorSession, pixel: Vector2i, button: Tool.Ink) -> void:
	if alt:
		pick(session, pixel)
		return
	var problem: String = session.begin_attributes(wanted(session, button))
	if not problem.is_empty():
		session.problem_found.emit(problem)
		return
	_session = session
	_last = pixel
	session.paint_attributes(pixel)


func drag(pixel: Vector2i) -> void:
	if _session == null or pixel == _last:
		return
	for point: Vector2i in Bresenham.line(_last, pixel):
		_session.paint_attributes(point)
	_last = pixel


func release(pixel: Vector2i) -> void:
	if _session == null:
		return
	drag(pixel)
	_session.end_attributes()
	_session = null


func cancel() -> void:
	if _session != null:
		_session.cancel_attributes()
	_session = null


func is_busy() -> bool:
	return _session != null


## Alt picks the cell's ink and paper rather than a pixel's colour.
func takes_alt() -> bool:
	return true


func cursor_size() -> int:
	return 1


func get_options() -> Array[ToolOption]:
	return [
		ToolOption.toggle("Ink", self, &"paint_ink"),
		ToolOption.toggle("Paper", self, &"paint_paper"),
		ToolOption.choice("Bright", self, &"bright", CHANGE_NAMES),
		ToolOption.choice("Flash", self, &"flash", CHANGE_NAMES),
	]


## The values a press of `button` paints, one per field of the session's
## paint_view() (-1 leaves a field): the first colour field takes the button's
## colour, the second the other button's; "bright" and "flash" flags follow the
## options. Empty without a view.
func wanted(session: EditorSession, button: Tool.Ink) -> PackedInt32Array:
	var view: AttributeView = session.paint_view()
	var values: PackedInt32Array = PackedInt32Array()
	if view == null:
		return values
	var colours_seen: int = 0
	for field: AttributeField in view.fields():
		var value: int = -1
		if field.kind == AttributeField.Kind.COLOR:
			if colours_seen == 0 and paint_ink:
				value = Tool.index_for(session.document, button)
			elif colours_seen == 1 and paint_paper:
				value = Tool.other_index_for(session.document, button)
			colours_seen += 1
		elif field.kind == AttributeField.Kind.FLAG:
			var change: int = bright if field.id == &"bright" else flash if field.id == &"flash" else Change.KEEP
			if change != Change.KEEP:
				value = 1 if change == Change.ON else 0
		values.append(mini(value, field.maximum))
	return values


## Makes the cell's first colour (ink) primary and its second (paper) secondary.
static func pick(session: EditorSession, pixel: Vector2i) -> void:
	var view: AttributeView = session.paint_view()
	var values: PackedInt32Array = session.attributes_at(pixel)
	if view == null or values.is_empty():
		return
	var colours: Array[int] = []
	var fields: Array[AttributeField] = view.fields()
	for at: int in mini(fields.size(), values.size()):
		if fields[at].kind == AttributeField.Kind.COLOR:
			colours.append(values[at])
	if colours.size() > 0 and colours[0] >= 0:
		session.document.primary_index = colours[0]
	if colours.size() > 1 and colours[1] >= 0:
		session.document.secondary_index = colours[1]
