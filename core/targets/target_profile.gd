class_name TargetProfile
extends RefCounted
## A machine PixelForge can make pictures for: its screen modes and its own file
## formats. Each machine is a plug-in module, a folder under core/targets with a
## class that extends this one, listed in TargetProfiles.built_in().
##
## A document made for a target keeps the profile, mode and screen ids
## (Document.target_*); the profile says what that means.

var id: StringName
## As the New dialog shows it ("ZX Spectrum").
var name: String
## The first is the default.
var modes: Array[TargetMode] = []
var exporters: Array[TargetExporter] = []


func _init(profile_id: StringName, profile_name: String) -> void:
	id = profile_id
	name = profile_name


## The mode with this id, or null.
func get_mode(mode_id: StringName) -> TargetMode:
	for mode: TargetMode in modes:
		if mode.id == mode_id:
			return mode
	return null


## The exporters that write this mode.
func exporters_for(mode_id: StringName) -> Array[TargetExporter]:
	var found: Array[TargetExporter] = []
	for exporter: TargetExporter in exporters:
		if exporter.writes_mode(mode_id):
			found.append(exporter)
	return found


## "ZX Spectrum, Screen" or "Amiga OCS, LowRes (PAL)".
func describe(mode: TargetMode, screen: TargetScreen) -> String:
	var text: String = "%s, %s" % [name, mode.name]
	if mode.screens.size() > 1 and screen != null:
		text += " (%s)" % screen.name
	return text


## A new document for a mode and screen: the screen's size and pixel shape, the
## mode's starting palette and one empty layer, marked as made for the target.
## Null for an unknown mode or screen.
func make_document(mode_id: StringName, screen_id: StringName) -> Document:
	var mode: TargetMode = get_mode(mode_id)
	var screen: TargetScreen = mode.get_screen(screen_id) if mode != null else null
	if screen == null:
		return null
	var made: Document = Document.create(screen.size, mode.starting_palette())
	made.pixel_aspect = screen.pixel_aspect
	made.set_target(id, mode.id, screen.id)
	return made
