class_name TargetProfile
extends RefCounted
## A machine PixelForge can make pictures for: its screen modes and its own file
## formats. Each machine is a plug-in module, a folder under core/targets with a
## class that extends this one, listed in TargetProfiles.built_in().
##
## A document made for a target keeps the profile, mode and screen ids
## (Document.target_*); the profile says what that means.
##
## Profiles belong to a platform: the machine family menus group them by (Image >
## Target has a submenu per platform). A platform with several profiles (the
## Amiga's chip sets: OCS, ECS) gives each an id starting with the platform's
## ("amiga_ocs") and a name starting with the platform's name ("Amiga OCS").

var id: StringName
## As the New dialog shows it ("ZX Spectrum", "Amiga OCS").
var name: String
## The machine family ("Amiga"); the name when the platform has one profile.
var platform: String
## The first is the default.
var modes: Array[TargetMode] = []
var exporters: Array[TargetExporter] = []


func _init(profile_id: StringName, profile_name: String, profile_platform: String = "") -> void:
	id = profile_id
	name = profile_name
	platform = profile_platform if not profile_platform.is_empty() else profile_name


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
	return "%s, %s" % [name, describe_mode(mode, screen)]


## The mode and screen alone: "LowRes (PAL)".
func describe_mode(mode: TargetMode, screen: TargetScreen) -> String:
	var text: String = mode.name
	if mode.screens.size() > 1 and screen != null:
		text += " (%s)" % screen.name
	return text


## The mode and screen ids of this machine a picture read from a common format
## was made for (an ILBM's display mode, IndexedPicture.display_mode), or empty.
## The picture's size and colours are as read. The default knows none.
func target_of(_picture: IndexedPicture) -> PackedStringArray:
	return PackedStringArray()


## The colours a picture this machine was made for (target_of()) shows, from the
## file's colours as read: what the machine's hardware makes of them, before the
## mode's palette rules (TargetMode.fitted_palette()). The default keeps them.
func file_colors(picture: IndexedPicture) -> PackedColorArray:
	return picture.colors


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
