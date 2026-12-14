class_name MigrationChain
extends RefCounted
## Brings documents saved by older versions of PixelForge up to date, one version
## at a time, before they are read (decision D-03 in TODO.md).
##
## To change the .pforge format: raise LATEST, add a step below that rewrites the
## old document.json into the new shape, and add a file saved in the old version to
## tests/data with a test that opens it.

const LATEST: int = 1


## Changes the contents of document.json in place. Damaged documents are left for
## the reader to complain about.
static func upgrade(_data: Dictionary, _version: int) -> void:
	# Version 1 is the first; there is nothing to upgrade yet.
	pass
