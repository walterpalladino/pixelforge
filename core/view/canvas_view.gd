class_name CanvasView
extends Control
## Shows a document: a checkerboard for transparent areas, then one LayerView per
## layer. Child order is the stacking order, bottom first, as in the document.
##
## The view fills its own rectangle with the whole document; whoever places it
## (canvas navigation, M0-20) sets its size to zoom and to correct the pixel aspect.
## The checkerboard is drawn by this node itself, behind its children, and keeps the
## same on-screen square size at every zoom.

const CHECKER_LIGHT: Color = Color(0.42, 0.42, 0.42)
const CHECKER_DARK: Color = Color(0.32, 0.32, 0.32)

## Side of one checkerboard square, in screen pixels.
@export var checker_size: int = 8:
	set(value):
		checker_size = maxi(1, value)
		_checker = _make_checker(checker_size)
		queue_redraw()

var document: Document:
	get:
		return _document
var palette_texture: PaletteTexture:
	get:
		return _palette_texture

var _document: Document = null
var _palette_texture: PaletteTexture = PaletteTexture.new()
var _views: Dictionary[Layer, LayerView] = {}
var _checker: ImageTexture = _make_checker(8)
var _tiles: int = 1


func _init() -> void:
	name = "CanvasView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# For the tiled checkerboard; layer views turn repeating off for themselves.
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


## Shows another document, or nothing for null.
func set_document(shown: Document) -> void:
	if _document != null:
		_document.layers_changed.disconnect(_sync_layers)
		_document.palette_changed.disconnect(_update_palette)
		_document.size_changed.disconnect(_on_size_changed)
	_document = shown
	if _document != null:
		_document.layers_changed.connect(_sync_layers)
		_document.palette_changed.connect(_update_palette)
		_document.size_changed.connect(_on_size_changed)
		custom_minimum_size = Vector2(_document.size)
		_update_palette()
	else:
		custom_minimum_size = Vector2.ZERO
	_sync_layers()


## The view showing a layer, or null.
func get_layer_view(layer: Layer) -> LayerView:
	if _views.has(layer):
		return _views[layer]
	return null


## The layer views, bottom first.
func get_layer_views() -> Array[LayerView]:
	var found: Array[LayerView] = []
	for child: Node in get_children():
		if child is LayerView:
			found.append(child as LayerView)
	return found


## Shows the document `count` × `count` times (3 for the tile-mode preview). The
## view's own rectangle then holds all the copies.
func set_tiles(count: int) -> void:
	_tiles = maxi(1, count)
	for view: LayerView in _views.values():
		view.set_tiles(_tiles)


func get_tiles() -> int:
	return _tiles


## Uploads every pending layer change now, instead of at the end of the frame.
func flush() -> void:
	for view: LayerView in _views.values():
		view.flush()


func _draw() -> void:
	draw_texture_rect(_checker, Rect2(Vector2.ZERO, size), true)


## Adds views for new layers, frees views of removed ones, and puts the children in
## the document's order.
func _sync_layers() -> void:
	var wanted: Array[Layer] = []
	if _document != null:
		wanted = _document.get_layers()
	for layer: Layer in _views.keys():
		if not wanted.has(layer):
			var gone: LayerView = _views[layer]
			_views.erase(layer)
			gone.detach()
			remove_child(gone)
			gone.queue_free()
	for at: int in wanted.size():
		var layer: Layer = wanted[at]
		if not _views.has(layer):
			var view: LayerView = LayerView.new(layer, _palette_texture)
			view.set_tiles(_tiles)
			_views[layer] = view
			add_child(view)
		move_child(_views[layer], at)


func _on_size_changed(new_size: Vector2i) -> void:
	custom_minimum_size = Vector2(new_size)


func _update_palette() -> void:
	_palette_texture.update(_document.get_palette())


static func _make_checker(square: int) -> ImageTexture:
	var picture: Image = Image.create_empty(square * 2, square * 2, false, Image.FORMAT_RGB8)
	picture.fill(CHECKER_LIGHT)
	picture.fill_rect(Rect2i(square, 0, square, square), CHECKER_DARK)
	picture.fill_rect(Rect2i(0, square, square, square), CHECKER_DARK)
	return ImageTexture.create_from_image(picture)
