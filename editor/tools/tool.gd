class_name Tool
extends RefCounted
## A drawing tool. The ToolManager sends it one press, any number of drags and one
## release (or a cancel) per stroke, in document pixels. Pixels may lie outside the
## document: tools clip, and lines that enter from outside still draw.
##
## A tool only holds the session during a stroke, so tools and sessions do not keep
## each other alive.

## PRIMARY is the left mouse button and paints with the primary index; SECONDARY is
## the right button and paints with the secondary index.
enum Ink { PRIMARY, SECONDARY }

## Stable name, for settings and shortcuts.
var id: StringName = &""
var label: String = ""
## The single key that selects the tool.
var key: Key = KEY_NONE
## Modifier keys held now: Shift constrains shapes, Alt draws them from the centre.
var shift: bool:
	get:
		return _shift
var alt: bool:
	get:
		return _alt

var _shift: bool = false
var _alt: bool = false


func press(_session: EditorSession, _pixel: Vector2i, _button: Ink) -> void:
	pass


func drag(_pixel: Vector2i) -> void:
	pass


func release(_pixel: Vector2i) -> void:
	pass


## Abandons the stroke, undoing whatever it changed.
func cancel() -> void:
	pass


## Whether a stroke is under way.
func is_busy() -> bool:
	return false


## Updates the modifier keys; tools showing a preview redraw it.
func set_modifiers(shift_down: bool, alt_down: bool) -> void:
	if shift_down == _shift and alt_down == _alt:
		return
	_shift = shift_down
	_alt = alt_down
	_modifiers_changed()


## The settings the options panel shows for this tool.
func get_options() -> Array[ToolOption]:
	var none: Array[ToolOption] = []
	return none


## Whether Alt held at the press is this tool's own modifier (the Select tool
## subtracts with it) rather than a call for the eyedropper.
func takes_alt() -> bool:
	return false


## Whether a floating selection stays afloat when this tool is used. Other tools
## commit it first, so they work on the layer as it will be.
func keeps_float() -> bool:
	return false


## Whether the session's symmetry mirrors what this tool paints.
func uses_symmetry() -> bool:
	return false


## The brush outline the canvas shows under the pointer.
func cursor_size() -> int:
	return 1


func cursor_shape() -> Brush.Shape:
	return Brush.Shape.SQUARE


## The outline itself, as edge segment pairs around the pointer pixel (see
## Brush.outline()). Tools with a custom brush show its shape.
func cursor_outline() -> PackedVector2Array:
	return Brush.outline(cursor_shape(), cursor_size())


## The guide the canvas draws during a stroke, in document coordinates: the start
## and end points, or nothing.
func guide_points() -> PackedVector2Array:
	return PackedVector2Array()


## Whether the guide is a radius (drawn with its circle) rather than a line.
func guide_is_radial() -> bool:
	return false


func _modifiers_changed() -> void:
	pass


## The palette index a button paints with.
static func index_for(document: Document, button: Ink) -> int:
	return document.primary_index if button == Ink.PRIMARY else document.secondary_index


## The index of the other button, which dithers and two-colour shapes mix in.
static func other_index_for(document: Document, button: Ink) -> int:
	return index_for(document, Ink.SECONDARY if button == Ink.PRIMARY else Ink.PRIMARY)
