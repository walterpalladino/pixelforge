class_name TargetClash
extends RefCounted
## A place in the picture that breaks a target's rule: a cell, or a run of pixels
## in a row, with what is wrong there. The clash overlay outlines `rect` (M7-02).

var rect: Rect2i
var message: String


func _init(place: Rect2i, what: String) -> void:
	rect = place
	message = what
