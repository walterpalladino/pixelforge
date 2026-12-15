class_name Layer
extends RefCounted
## One layer of a document: an RG8 picture of palette indices (see IndexImage),
## plus how it shows and animates.
##
## Pixel writes do not emit a signal each, which would be far too slow for a
## stroke. Whoever writes calls mark_changed() with the dirty rectangle, once per
## stroke segment, and views upload the picture then.

signal pixels_changed(rect: Rect2i)
## Name, kind, visibility, locks or cycling switches changed.
signal properties_changed
## The layer's own cycle ranges changed.
signal ranges_changed

## PIXEL is a normal indexed layer. TEXT keeps its text and re-draws its pixels
## from it. REFERENCE holds a truecolour picture to trace over: it is never
## exported and tools cannot paint on it.
enum Kind { PIXEL, TEXT, REFERENCE }

var name: String = "Layer":
	set(value):
		if value != name:
			name = value
			properties_changed.emit()
var kind: Kind = Kind.PIXEL:
	set(value):
		if value != kind:
			kind = value
			properties_changed.emit()
var visible: bool = true:
	set(value):
		if value != visible:
			visible = value
			properties_changed.emit()
## Blocks all edits.
var locked: bool = false:
	set(value):
		if value != locked:
			locked = value
			properties_changed.emit()
## Paint only where the layer is already opaque, and never change coverage.
var alpha_lock: bool = false:
	set(value):
		if value != alpha_lock:
			alpha_lock = value
			properties_changed.emit()
## Animate with the document's cycle ranges instead of the layer's own.
var use_document_ranges: bool = false:
	set(value):
		if value != use_document_ranges:
			use_document_ranges = value
			properties_changed.emit()
## Turns this layer's animation on or off.
var cycling_enabled: bool = true:
	set(value):
		if value != cycling_enabled:
			cycling_enabled = value
			properties_changed.emit()
## The layer's own ranges, up to eight.
var cycle_ranges: CycleRangeSet:
	get:
		return _cycle_ranges
## For REFERENCE layers: the truecolour picture, or null.
var reference_image: Image = null:
	set(value):
		reference_image = value
		properties_changed.emit()
## For TEXT layers: the text its pixels are drawn from (null otherwise). Whoever
## changes it draws the pixels again; the layer stores both.
var text_style: TextStyle = null:
	set(value):
		text_style = value
		properties_changed.emit()
## For REFERENCE layers: display-only opacity, 0 to 1.
var reference_opacity: float = 0.5:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if clamped != reference_opacity:
			reference_opacity = clamped
			properties_changed.emit()

var _image: Image
var _cycle_ranges: CycleRangeSet = CycleRangeSet.new()


func _init(size: Vector2i, layer_name: String = "Layer", layer_kind: Kind = Kind.PIXEL) -> void:
	_image = IndexImage.create(size)
	name = layer_name
	kind = layer_kind
	_cycle_ranges.changed.connect(_on_ranges_changed)


func get_size() -> Vector2i:
	return _image.get_size()


## The RG8 picture. Writes to it directly skip the locks; tools use set_pixel().
func get_image() -> Image:
	return _image


## Replaces the whole picture, for loading and undo. It must be RG8 and the layer's size.
func set_image(picture: Image) -> bool:
	if picture == null or picture.get_format() != IndexImage.FORMAT or picture.get_size() != get_size():
		return false
	_image = picture
	pixels_changed.emit(Rect2i(Vector2i.ZERO, get_size()))
	return true


## Replaces the picture with one of any size, for canvas operations. Only the
## Document calls this, so that every layer keeps the document's size.
func _replace_image(picture: Image) -> void:
	_image = picture
	pixels_changed.emit(Rect2i(Vector2i.ZERO, get_size()))


func has_point(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < _image.get_width() and y < _image.get_height()


## Whether tools may paint on the layer: Pixel layers that are not locked.
func is_paintable() -> bool:
	return kind == Kind.PIXEL and not locked


func get_index(x: int, y: int) -> int:
	return IndexImage.get_index(_image, x, y)


## 0 for transparent, 255 for opaque.
func get_coverage(x: int, y: int) -> int:
	return IndexImage.get_coverage(_image, x, y)


func is_opaque(x: int, y: int) -> bool:
	return get_coverage(x, y) != IndexImage.TRANSPARENT


## Writes one pixel, unless the layer refuses it. Any coverage above 0 counts as
## opaque; transparent pixels are stored as index 0. Returns whether the pixel changed.
func set_pixel(x: int, y: int, index: int, coverage: int = IndexImage.OPAQUE) -> bool:
	if not is_paintable() or not has_point(x, y):
		return false
	var opaque: bool = coverage > IndexImage.TRANSPARENT
	if alpha_lock and (not opaque or not is_opaque(x, y)):
		return false
	var wanted: Color = IndexImage.encode(index, coverage)
	if _image.get_pixel(x, y) == wanted:
		return false
	_image.set_pixel(x, y, wanted)
	return true


## Tells views that pixels inside `rect` changed. Call once per stroke segment.
func mark_changed(rect: Rect2i) -> void:
	var inside: Rect2i = rect.intersection(Rect2i(Vector2i.ZERO, get_size()))
	if inside.has_area():
		pixels_changed.emit(inside)


## A deep copy: pixels, ranges and the reference picture are copied too.
func clone() -> Layer:
	var copy: Layer = Layer.new(get_size(), name, kind)
	copy._image = _image.duplicate() as Image
	copy.visible = visible
	copy.locked = locked
	copy.alpha_lock = alpha_lock
	copy.use_document_ranges = use_document_ranges
	copy.cycling_enabled = cycling_enabled
	for cycle: CycleRange in _cycle_ranges.get_ranges():
		copy._cycle_ranges.add(cycle.clone())
	if reference_image != null:
		copy.reference_image = reference_image.duplicate() as Image
	copy.reference_opacity = reference_opacity
	if text_style != null:
		copy.text_style = text_style.clone()
	return copy


func _on_ranges_changed() -> void:
	ranges_changed.emit()
