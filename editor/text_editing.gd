class_name TextEditing
extends RefCounted
## The text being typed with the Text tool, until it is committed or cancelled:
## its style (string, font, place, indices), the caret, and what it draws.
##
## New text shows as an overlay over the canvas. A Text layer being edited is
## drawn again on the layer itself at each change, and put back on cancel.

var style: TextStyle
## Characters before the caret.
var caret: int = 0
## The Text layer being edited, or null for new text.
var layer: Layer = null
var output: TextTool.Output = TextTool.Output.RASTERIZE
## The edited layer's text and picture from before, for undo and cancel.
var style_before: TextStyle = null
var picture_before: Image = null
## The latest drawing of the text, and where the caret stands (document pixels).
var drawn: TextRasterizer.Result = null
var caret_rect: Rect2i = Rect2i()


func is_new() -> bool:
	return layer == null
