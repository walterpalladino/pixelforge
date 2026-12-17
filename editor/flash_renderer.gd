class_name FlashRenderer
extends RefCounted
## Keeps the second half of FLASH drawn (M7-07): a picture of the document's size
## (RGBA8) where each flashing cell shows its two colours swapped (the one most of
## its pixels show and the other: ink and paper), clear elsewhere. The canvas shows
## it over the pixels for every other `seconds()` of the cycling clock. Redrawn
## where pixels change at most once per frame, and whole when the flags, layers,
## palette, background or target change. Owned by EditorSession as `flash`.

## The picture changed, or flashing started or stopped.
signal changed

var _document: Document = null
var _cell: Vector2i = Vector2i.ZERO
var _seconds: float = 0.32
var _image: Image = null
var _dirty: Rect2i = Rect2i()
var _pending: bool = false
## What a full redraw depends on besides pixels, to notice when it changes.
var _background: int = -1
var _target: String = ""
var _flags: PackedByteArray = PackedByteArray()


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


## Looks the target and flags up again and draws the whole picture.
func refresh() -> void:
	_pending = false
	_dirty = Rect2i()
	_background = _document.background_index
	_target = TargetCheck.target_text(_document)
	_flags = _document.target_flags
	var choice: TargetProfiles.Choice = TargetProfiles.choice_of(_document)
	_cell = choice.mode.flash_cell if choice != null else Vector2i.ZERO
	if choice != null:
		_seconds = maxf(0.02, choice.mode.flash_seconds)
	_image = null
	if _cell != Vector2i.ZERO and _document.target_flag_cell == _cell and _any_flash():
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


func _any_flash() -> bool:
	for flags: int in _flags:
		if flags & Document.FLAG_FLASH != 0:
			return true
	return false


## Draws the whole cells `area` touches.
func _draw(area: Rect2i) -> void:
	var size: Vector2i = _document.size
	var picture: Image = TargetCheck.picture_of(_document)
	var data: PackedByteArray = picture.get_data()
	var colors: PackedColorArray = _document.get_palette().get_colors()
	var background: int = _document.background_index
	var first: Vector2i = Vector2i(floori(float(area.position.x) / _cell.x), floori(float(area.position.y) / _cell.y))
	var last: Vector2i = Vector2i(floori(float(area.end.x - 1) / _cell.x), floori(float(area.end.y - 1) / _cell.y))
	for row: int in range(first.y, last.y + 1):
		for column: int in range(first.x, last.x + 1):
			var place: Rect2i = Rect2i(Vector2i(column, row) * _cell, _cell).intersection(Rect2i(Vector2i.ZERO, size))
			_image.fill_rect(place, Color(0, 0, 0, 0))
			if _document.flags_at(place.position) & Document.FLAG_FLASH == 0:
				continue
			var counts: PackedInt32Array = PackedInt32Array()
			counts.resize(256)
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					counts[TargetRule.index_at(data, size.x, x, y, background)] += 1
			var first_index: int = -1
			var second_index: int = -1
			for index: int in 256:
				if counts[index] == 0:
					continue
				if first_index < 0 or counts[index] > counts[first_index]:
					second_index = first_index
					first_index = index
				elif second_index < 0 or counts[index] > counts[second_index]:
					second_index = index
			if second_index < 0:
				continue
			var swap_first: Color = _color(colors, second_index)
			var swap_second: Color = _color(colors, first_index)
			for y: int in range(place.position.y, place.end.y):
				for x: int in range(place.position.x, place.end.x):
					var index: int = TargetRule.index_at(data, size.x, x, y, background)
					if index == first_index:
						_image.set_pixel(x, y, swap_first)
					elif index == second_index:
						_image.set_pixel(x, y, swap_second)


static func _color(colors: PackedColorArray, index: int) -> Color:
	var color: Color = colors[index] if index < colors.size() else Color.BLACK
	color.a = 1.0
	return color


func _on_pixels_changed(layer: Layer, rect: Rect2i) -> void:
	if _image == null or not layer.visible or layer.kind == Layer.Kind.REFERENCE:
		return
	_dirty = rect if not _dirty.has_area() else _dirty.merge(rect)
	if not _pending:
		_pending = true
		flush.call_deferred()


func _on_layer_properties_changed(_layer: Layer) -> void:
	refresh()


func _on_properties_changed() -> void:
	if _document.background_index != _background or TargetCheck.target_text(_document) != _target \
			or _document.target_flags != _flags:
		refresh()


func _on_size_changed(_size: Vector2i) -> void:
	refresh()
