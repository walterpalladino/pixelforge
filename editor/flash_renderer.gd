class_name FlashRenderer
extends RefCounted
## Keeps the second half of FLASH drawn (M7-07): a picture of the document's size
## (RGBA8) where each flashing cell looks as the target's first attribute view
## draws its other half (AttributeView.render_flash(): the Spectrum's ink and paper
## swapped), clear elsewhere. The canvas shows it over the pixels for every other
## `seconds()` of the cycling clock. Redrawn where pixels or kept cells change at
## most once per frame, and whole when the layers, palette, background or target
## change. Owned by EditorSession as `flash`.

## The picture changed, or flashing started or stopped.
signal changed

var _document: Document = null
var _mode: TargetMode = null
var _view: AttributeView = null
var _seconds: float = 0.32
var _image: Image = null
var _dirty: Rect2i = Rect2i()
var _pending: bool = false
## What a full redraw depends on besides pixels, to notice when it changes.
var _background: int = -1
var _target: String = ""
var _cells: TargetCells = null


func set_document(document: Document) -> void:
	if _document != null:
		_document.layer_pixels_changed.disconnect(_on_pixels_changed)
		_document.layers_changed.disconnect(refresh)
		_document.layer_properties_changed.disconnect(_on_layer_properties_changed)
		_document.properties_changed.disconnect(_on_properties_changed)
		_document.size_changed.disconnect(_on_size_changed)
		_document.palette_changed.disconnect(refresh)
	_document = document
	_document.layer_pixels_changed.connect(_on_pixels_changed)
	_document.layers_changed.connect(refresh)
	_document.layer_properties_changed.connect(_on_layer_properties_changed)
	_document.properties_changed.connect(_on_properties_changed)
	_document.size_changed.connect(_on_size_changed)
	_document.palette_changed.connect(refresh)
	refresh()


## Whether any cell flashes.
func is_flashing() -> bool:
	return _image != null


## How long each half of a flash lasts.
func seconds() -> float:
	return _seconds


## Whether the cells show their colours swapped at `time` seconds.
func is_swapped(time: float) -> bool:
	return _image != null and floori(time / _seconds + CycleMath.STEP_EPSILON) % 2 == 1


## The swapped picture, or null when no cell flashes.
func get_image() -> Image:
	flush()
	return _image


## Looks the target and cells up again and draws the whole picture.
func refresh() -> void:
	_pending = false
	_dirty = Rect2i()
	_background = _document.background_index
	_target = TargetCheck.target_text(_document)
	_cells = _document.target_cells
	var choice: TargetProfiles.Choice = TargetProfiles.choice_of(_document)
	_mode = choice.mode if choice != null and choice.mode.flash and not choice.mode.attribute_views.is_empty() else null
	_view = _mode.attribute_views[0] if _mode != null else null
	if _mode != null:
		_seconds = maxf(0.02, _mode.flash_seconds)
	_image = null
	var kept: TargetCells = TargetCheck.cells_of(_document, _mode)
	if kept != null and kept.flags.count(0) != kept.flags.size():
		_image = Image.create_empty(_document.size.x, _document.size.y, false, Image.FORMAT_RGBA8)
		_draw(Rect2i(Vector2i.ZERO, _document.size))
	changed.emit()


## Draws the cells changed since the last time now, rather than at the end of
## the frame.
func flush() -> void:
	if not _pending:
		return
	_pending = false
	var area: Rect2i = _dirty
	_dirty = Rect2i()
	if _image == null or not area.has_area():
		return
	_draw(area)
	changed.emit()


## Draws the flashing cells `area` touches, and clears the others.
func _draw(area: Rect2i) -> void:
	var shown: AttributePicture = AttributePicture.of(_document, _mode)
	var cells: TargetCells = shown.cells
	var touched: Rect2i = cells.cells_in(area)
	for row: int in range(touched.position.y, touched.end.y):
		for column: int in range(touched.position.x, touched.end.x):
			var place: Rect2i = Rect2i(Vector2i(column, row) * cells.cell, cells.cell).intersection(
				Rect2i(Vector2i.ZERO, _document.size))
			_image.fill_rect(place, Color(0, 0, 0, 0))
			if cells.flags_at(place.position) & TargetCells.FLAG_FLASH != 0:
				_view.render_flash(shown, place, _image)


func _on_pixels_changed(layer: Layer, rect: Rect2i) -> void:
	if _image == null or layer != null and (not layer.visible or layer.kind == Layer.Kind.REFERENCE):
		return
	_dirty = rect if not _dirty.has_area() else _dirty.merge(rect)
	if not _pending:
		_pending = true
		flush.call_deferred()


func _on_layer_properties_changed(_layer: Layer) -> void:
	refresh()


func _on_properties_changed() -> void:
	if _document.background_index != _background or TargetCheck.target_text(_document) != _target:
		refresh()
		return
	var cells: TargetCells = _document.target_cells
	var area: Rect2i = AttributeRenderer.cells_changed(cells, _cells, _document.size)
	_cells = cells
	if not area.has_area():
		return
	var kept: TargetCells = TargetCheck.cells_of(_document, _mode)
	var flashing: bool = kept != null and kept.flags.count(0) != kept.flags.size()
	if flashing != (_image != null):
		refresh()
	elif _image != null:
		_on_pixels_changed(null, area)


func _on_size_changed(_size: Vector2i) -> void:
	refresh()
