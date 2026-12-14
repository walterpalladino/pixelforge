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


## The palette index a button paints with.
static func index_for(document: Document, button: Ink) -> int:
	return document.primary_index if button == Ink.PRIMARY else document.secondary_index
