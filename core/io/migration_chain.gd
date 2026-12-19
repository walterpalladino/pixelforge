class_name MigrationChain
extends RefCounted
## Brings documents saved by older versions of PixelForge up to date, one version
## at a time, before they are read (decision D-03 in TODO.md).
##
## To change the .pforge format: raise LATEST, add a step below that rewrites the
## old document.json into the new shape, describe it in docs/FILE_FORMAT.md, and
## keep the files in tests/data opening (see that page). Format 6 is PixelForge
## 0.1.0's, frozen in tests/data/v6_release.pforge.

## 1: the first format.
## 2: adds "palette_blend" (palette blending over time, M3-08).
## 3: adds "fonts" (embedded font files) and "text" on Text layers (M4-12, M4-17).
## 4: adds "target" (the retro target's profile, mode and screen ids, M7-01).
## 5: adds "flag_width", "flag_height" and "flags" to "target" (per-cell flags
##    such as FLASH, M7-07).
## 6: "target" keeps "cell_width", "cell_height" (were "flag_width",
##    "flag_height"), "flags" and "colors" (each cell's kept colours, such as the
##    ZX Spectrum's ink and paper, M7-08).
const LATEST: int = 6


## Changes the contents of document.json in place. Damaged documents are left for
## the reader to complain about.
static func upgrade(data: Dictionary, version: int) -> void:
	if version < 2:
		_add_palette_blend(data)
	if version < 3:
		_add_fonts(data)
	if version < 4:
		_add_target(data)
	if version < 5:
		_add_target_flags(data)
	if version < 6:
		_add_cell_colors(data)


## Version 5 kept flags only, with cells named "flag_width" and "flag_height".
static func _add_cell_colors(data: Dictionary) -> void:
	if not data.get("target") is Dictionary:
		return
	var target: Dictionary = data["target"]
	if target.has("flag_width"):
		target["cell_width"] = target["flag_width"]
		target.erase("flag_width")
	if target.has("flag_height"):
		target["cell_height"] = target["flag_height"]
		target.erase("flag_height")
	if not target.has("colors"):
		target["colors"] = ""


## Version 4 kept no per-cell flags: none.
static func _add_target_flags(data: Dictionary) -> void:
	if not data.get("target") is Dictionary:
		return
	var target: Dictionary = data["target"]
	if not target.has("flags"):
		target["flag_width"] = 0
		target["flag_height"] = 0
		target["flags"] = ""


## Version 3 had no retro targets: none.
static func _add_target(data: Dictionary) -> void:
	if not data.has("target"):
		data["target"] = {"profile": "", "mode": "", "screen": ""}


## Version 2 had no embedded fonts. Its Text layers (if any) had no text, so
## they become Pixel layers that keep their pixels.
static func _add_fonts(data: Dictionary) -> void:
	if not data.has("fonts"):
		data["fonts"] = []
	if not data.get("layers") is Array:
		return
	var layers: Array = data["layers"]
	for at: int in layers.size():
		if not layers[at] is Dictionary:
			continue
		var layer: Dictionary = layers[at]
		if layer.get("kind", "") == "TEXT" and not layer.has("text"):
			layer["kind"] = "PIXEL"


## Version 1 had no palette blend: an empty one, switched off.
static func _add_palette_blend(data: Dictionary) -> void:
	if not data.has("palette_blend"):
		data["palette_blend"] = {"enabled": false, "stops": []}
