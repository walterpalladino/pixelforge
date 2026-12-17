class_name AttributeRenderer
extends RefCounted
## Keeps the attribute view (M7-05) of the document drawn: the view chosen among
## the target mode's (none by default), and its picture, redrawn where pixels
## change at most once per frame, and whole when the layers, palette, background
## or target change. Owned by EditorSession as `attributes`.

## The picture changed, or another view was chosen.
signal changed

var _document: Document = null
var _mode: TargetMode = null
var _view: AttributeView = null
## The chosen view's id, kept while the target has no such view.
var _view_id: StringName = &""
var _image: Image = null
var _dirty: Rect2i = Rect2i()
var _pending: bool = false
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


## The views the document's target mode offers (empty without a known target).
func views() -> Array[AttributeView]:
	if _mode == null:
		return []
	return _mode.attribute_views


## The view shown, or null.
func get_view() -> AttributeView:
	return _view


## Shows the mode's view `view_id`; an empty id (or one the mode lacks) shows
## none. Returns whether a view is shown.
func show_view(view_id: StringName) -> bool:
	_view_id = view_id
	refresh()
	return _view != null


## The view's picture (RGBA8, the document's size), or null when none is shown.
func get_image() -> Image:
	flush()
	return _image


## The view's values for the cell holding `pixel`.
func values(pixel: Vector2i) -> PackedInt32Array:
	if _view == null or not Rect2i(Vector2i.ZERO, _document.size).has_point(pixel):
		return PackedInt32Array()
	return _view.values(shown(), pixel)


## The values of the cell holding `pixel`, for the status bar; empty when no view
## is shown or the pixel lies outside.
func describe(pixel: Vector2i) -> String:
	if _view == null or not Rect2i(Vector2i.ZERO, _document.size).has_point(pixel):
		return ""
	return _view.describe(shown(), pixel)


## The document as the views read it, with what the target keeps per cell.
func shown() -> AttributePicture:
	return AttributePicture.of(_document, _mode)


## Looks the target and view up again and draws the whole picture.
func refresh() -> void:
	_pending = false
	_dirty = Rect2i()
	_background = _document.background_index
	_target = TargetCheck.target_text(_document)
	_cells = _document.target_cells
	var choice: TargetProfiles.Choice = TargetProfiles.choice_of(_document)
	_mode = choice.mode if choice != null else null
	_view = null
	for view: AttributeView in views():
		if view.id == _view_id:
			_view = view
	_image = null
	if _view != null:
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
	if _view == null or not area.has_area():
		return
	_draw(area)
	changed.emit()


func _draw(area: Rect2i) -> void:
	_view.render(shown(), _view.cells_of(area, _document.size), _image)


func _on_pixels_changed(layer: Layer, rect: Rect2i) -> void:
	if _view == null or layer != null and (not layer.visible or layer.kind == Layer.Kind.REFERENCE):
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
	var area: Rect2i = cells_changed(cells, _cells, _document.size)
	_cells = cells
	if _view != null and area.has_area():
		_on_pixels_changed(null, area)


## Where kept cells changed between `before` and `after` (either may be null).
static func cells_changed(after: TargetCells, before: TargetCells, canvas: Vector2i) -> Rect2i:
	if after == null and before == null:
		return Rect2i()
	if after == null:
		return before.changed_area(TargetCells.make(canvas, before.cell, before.per_cell), canvas)
	if before == null:
		return after.changed_area(TargetCells.make(canvas, after.cell, after.per_cell), canvas)
	return after.changed_area(before, canvas)


func _on_size_changed(_size: Vector2i) -> void:
	refresh()
