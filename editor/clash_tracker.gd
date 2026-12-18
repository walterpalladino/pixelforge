class_name ClashTracker
extends RefCounted
## Keeps the places that break the document's retro target up to date (M7-02),
## for the clash overlay and the status bar, and later strict mode and auto-fix.
##
## Pixel changes are gathered and checked at most once per frame, and only where
## they happened: each rule checks the places around the changed area again, and
## a clash that reached into that area is checked again whole. Layers, visibility,
## the background index or the target changing check everything again.

## The clashes changed.
signal changed

var _document: Document = null
var _mode: TargetMode = null
## One entry per rule of the mode, in the mode's order.
var _found: Array[Found] = []
var _dirty: Rect2i = Rect2i()
var _pending: bool = false
## What a full check depends on besides pixels, to notice when it changes.
var _background: int = -1
var _target: String = ""


## One rule's clashes.
class Found:
	extends RefCounted
	var rule: TargetRule
	var clashes: Array[TargetClash] = []


func set_document(document: Document) -> void:
	if _document != null:
		_document.layer_pixels_changed.disconnect(_on_pixels_changed)
		_document.layers_changed.disconnect(check_all)
		_document.layer_properties_changed.disconnect(_on_layer_properties_changed)
		_document.properties_changed.disconnect(_on_properties_changed)
		_document.size_changed.disconnect(_on_size_changed)
		_document.palette_changed.disconnect(_on_palette_changed)
	_document = document
	_document.layer_pixels_changed.connect(_on_pixels_changed)
	_document.layers_changed.connect(check_all)
	_document.layer_properties_changed.connect(_on_layer_properties_changed)
	_document.properties_changed.connect(_on_properties_changed)
	_document.size_changed.connect(_on_size_changed)
	_document.palette_changed.connect(_on_palette_changed)
	check_all()


## Whether the document follows a target PixelForge knows.
func has_target() -> bool:
	return _mode != null


## Every clash, rule by rule.
func clashes() -> Array[TargetClash]:
	flush()
	var all: Array[TargetClash] = []
	for found: Found in _found:
		all.append_array(found.clashes)
	return all


func count() -> int:
	return clashes().size()


## The places of every clash.
func rects() -> Array[Rect2i]:
	var places: Array[Rect2i] = []
	for clash: TargetClash in clashes():
		places.append(clash.rect)
	return places


## The first clash at `pixel`, or null.
func clash_at(pixel: Vector2i) -> TargetClash:
	for clash: TargetClash in clashes():
		if clash.rect.has_point(pixel):
			return clash
	return null


## Looks the target up again and checks the whole picture now.
func check_all() -> void:
	_pending = false
	_dirty = Rect2i()
	_background = _document.background_index
	_target = TargetCheck.target_text(_document)
	var choice: TargetProfiles.Choice = TargetProfiles.choice_of(_document)
	_mode = choice.mode if choice != null else null
	_found.clear()
	if _mode != null:
		var picture: Image = TargetCheck.picture_of(_document)
		var whole: Rect2i = Rect2i(Vector2i.ZERO, _document.size)
		for rule: TargetRule in _mode.rules:
			var found: Found = Found.new()
			found.rule = rule
			found.clashes = rule.check(picture, _document.background_index, rule.places(whole, _document.size),
				_document.get_palette().get_colors())
			_found.append(found)
	changed.emit()


## Checks the pixels changed since the last check now, rather than at the end of
## the frame.
func flush() -> void:
	if not _pending:
		return
	_pending = false
	var area: Rect2i = _dirty
	_dirty = Rect2i()
	if _mode == null or not area.has_area():
		return
	var picture: Image = TargetCheck.picture_of(_document)
	for found: Found in _found:
		_recheck(found, picture, area)
	changed.emit()


## Checks the places around `area` again. Clashes reaching into them are taken
## out and their places checked too, until no clash crosses the edge.
func _recheck(found: Found, picture: Image, area: Rect2i) -> void:
	var size: Vector2i = _document.size
	var checked: Rect2i = found.rule.places(area, size)
	var kept: Array[TargetClash] = found.clashes
	var grew: bool = true
	while grew:
		grew = false
		var outside: Array[TargetClash] = []
		for clash: TargetClash in kept:
			if clash.rect.intersects(checked):
				checked = checked.merge(clash.rect)
				grew = true
			else:
				outside.append(clash)
		kept = outside
		checked = found.rule.places(checked, size)
	kept.append_array(found.rule.check(picture, _document.background_index, checked,
		_document.get_palette().get_colors()))
	found.clashes = kept


func _on_pixels_changed(layer: Layer, rect: Rect2i) -> void:
	if _mode == null or not layer.visible or layer.kind == Layer.Kind.REFERENCE:
		return
	_dirty = rect if not _dirty.has_area() else _dirty.merge(rect)
	if not _pending:
		_pending = true
		flush.call_deferred()


func _on_layer_properties_changed(_layer: Layer) -> void:
	# Shown, hidden or turned into a Reference layer: what is exported changed.
	check_all()


func _on_properties_changed() -> void:
	if _document.background_index != _background or TargetCheck.target_text(_document) != _target:
		check_all()


func _on_size_changed(_size: Vector2i) -> void:
	check_all()


## Rules that look at colours (HAM, M7-20) are checked again.
func _on_palette_changed() -> void:
	if _mode == null:
		return
	for rule: TargetRule in _mode.rules:
		if rule.uses_colors:
			check_all()
			return
