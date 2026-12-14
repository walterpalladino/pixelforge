class_name MigrationChain
extends RefCounted
## Brings documents saved by older versions of PixelForge up to date, one version
## at a time, before they are read (decision D-03 in TODO.md).
##
## To change the .pforge format: raise LATEST, add a step below that rewrites the
## old document.json into the new shape, and add a file saved in the old version to
## tests/data with a test that opens it.

## 1: the first format.
## 2: adds "palette_blend" (palette blending over time, M3-08).
const LATEST: int = 2


## Changes the contents of document.json in place. Damaged documents are left for
## the reader to complain about.
static func upgrade(data: Dictionary, version: int) -> void:
	if version < 2:
		_add_palette_blend(data)


## Version 1 had no palette blend: an empty one, switched off.
static func _add_palette_blend(data: Dictionary) -> void:
	if not data.has("palette_blend"):
		data["palette_blend"] = {"enabled": false, "stops": []}
