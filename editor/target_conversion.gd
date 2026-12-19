class_name TargetConversion
extends RefCounted
## A conversion to a target (EditorSession.convert_to_target()) in three steps,
## so the slow middle can run on a worker thread (WorkDialog) while the app keeps
## drawing:
## 1. EditorSession.begin_target_conversion(), on the main thread: checks, and
##    copies what the conversion needs (the picture as shown, the palette).
## 2. compute(), anywhere: works only on those copies, never on the document.
## 3. EditorSession.finish_target_conversion(), on the main thread: changes the
##    document, as one undo step.

## Why it cannot go on ("" while it can).
var problem: String = ""
## What the undo step is called ("Convert to ZX Spectrum Screen").
var what: String = ""
## The target as the user knows it ("ZX Spectrum Screen").
var target_name: String = ""

var document: Document
var profile_id: StringName
var mode_id: StringName
var screen_id: StringName
var mode: TargetMode
var screen: TargetScreen
var fit: TargetConvert.Fit
var flatten: bool
var dithering: ColorMapper.Dithering
var preparing: bool
## The shown layers' places, top first.
var shown: Array[int] = []
var from_aspect: float
var background_color: Color
var old_colors: PackedColorArray
var background_index: int
## A copy of the document's palette.
var start_palette: Palette
## The picture as shown, full colour (TargetConvert.shown_rgb()).
var picture: Image

# Made by compute() ------------------------------------------------------------------

var computed: bool = false
var palette: Palette
## Old entry → new entry.
var table: PackedByteArray
var background: int
## The converted picture (IndexImage data, the screen's size).
var converted: PackedByteArray


## The slow part: fits the picture to the screen, chooses the palette and lets the
## mode convert it. Touches only this object's copies.
func compute() -> void:
	var rgb: Image = TargetConvert.fitted(picture, screen.size, fit, background_color, preparing, from_aspect,
		screen.pixel_aspect)
	if preparing:
		rgb = PicturePrep.boosted(rgb)
	palette = mode.palette_for(rgb, start_palette)
	var new_colors: PackedColorArray = palette.get_colors()
	table = TargetConvert.nearest_table(old_colors, new_colors, mini(new_colors.size(), mode.colors))
	background = table[background_index]
	converted = mode.convert(rgb, palette, background, dithering).get_data()
	computed = true
