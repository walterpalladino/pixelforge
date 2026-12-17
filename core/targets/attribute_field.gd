class_name AttributeField
extends RefCounted
## One value an attribute view keeps per cell (M7-05): the Spectrum's ink, paper,
## BRIGHT and FLASH, a C64 cell's screen RAM colours, an Amiga pixel's plane bits.

enum Kind {
	## A palette index.
	COLOR,
	## 0 or 1.
	FLAG,
	## 0 to `maximum`.
	NUMBER,
}

var id: StringName
## As the user sees it ("Ink").
var name: String
var kind: Kind
## The largest value (palette size - 1 for colours, 1 for flags).
var maximum: int


func _init(field_id: StringName, field_name: String, field_kind: Kind = Kind.COLOR, largest: int = 255) -> void:
	id = field_id
	name = field_name
	kind = field_kind
	maximum = 1 if field_kind == Kind.FLAG else maxi(0, largest)
