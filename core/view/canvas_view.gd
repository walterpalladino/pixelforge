class_name CanvasView
extends Control
## Shows a document: a checkerboard for transparent areas, then one LayerView per
## layer. Child order is the stacking order, bottom first, as in the document.
##
## Colour cycling: each layer view gets its uniforms for the cycling time (from
## the CycleClock) whenever the time, the cycling switch or any range changes.
## Palette blending (time of day) works the same way: every palette has its own
## texture, and each layer view gets the two palettes and the mix for that time.
## With cycling switched off the canvas shows the active palette alone.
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
## One texture per document palette, for blending.
var _textures: Dictionary[Palette, PaletteTexture] = {}
var _views: Dictionary[Layer, LayerView] = {}
var _checker: ImageTexture = _make_checker(8)
var _tiles: int = 1
var _cycle_time: float = 0.0
var _cycling_enabled: bool = true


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
		_document.ranges_changed.disconnect(refresh_cycling)
		_document.blend_changed.disconnect(refresh_cycling)
		_document.layer_ranges_changed.disconnect(_on_layer_changed)
		_document.layer_properties_changed.disconnect(_on_layer_changed)
	_document = shown
	if _document != null:
		_document.layers_changed.connect(_sync_layers)
		_document.palette_changed.connect(_update_palette)
		_document.size_changed.connect(_on_size_changed)
		_document.ranges_changed.connect(refresh_cycling)
		_document.blend_changed.connect(refresh_cycling)
		_document.layer_ranges_changed.connect(_on_layer_changed)
		_document.layer_properties_changed.connect(_on_layer_changed)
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


## Shows the cycling at document time `t`.
func set_cycle_time(t: float) -> void:
	_cycle_time = t
	refresh_cycling()


## Whole-document cycling switch: off shows every index in its own colour.
func set_cycling_enabled(on: bool) -> void:
	_cycling_enabled = on
	refresh_cycling()


func get_cycle_time() -> float:
	return _cycle_time


## Recomputes every layer's cycling and palette blend uniforms.
func refresh_cycling() -> void:
	for view: LayerView in _views.values():
		_apply_cycling(view)


## The palettes the canvas mixes now, or null when it shows the active palette alone.
func get_shown_blend() -> PaletteBlend.Sample:
	if _document == null or not _cycling_enabled:
		return null
	return _document.palette_blend.sample(_cycle_time)


## The texture of one of the document's palettes, or null.
func get_texture_for(palette: Palette) -> PaletteTexture:
	return _textures.get(palette, null)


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
			_apply_cycling(view)
			_views[layer] = view
			add_child(view)
		move_child(_views[layer], at)


func _apply_cycling(view: LayerView) -> void:
	var ranges: Array[CycleRange] = CycleMath.effective_ranges(_document, view.layer, _cycling_enabled)
	view.show_cycling(CycleMath.uniforms_at(ranges, _cycle_time))
	var shown: PaletteBlend.Sample = get_shown_blend()
	if shown == null or not _textures.has(shown.from) or not _textures.has(shown.to):
		view.set_palettes(_palette_texture.texture, _palette_texture.texture, 0)
	else:
		view.set_palettes(_textures[shown.from].texture, _textures[shown.to].texture,
			CycleMath.weight_of(shown.factor))


func _on_layer_changed(layer: Layer) -> void:
	if _views.has(layer):
		_apply_cycling(_views[layer])


func _on_size_changed(new_size: Vector2i) -> void:
	custom_minimum_size = Vector2(new_size)


## Uploads every palette (1 KB each) and drops textures of removed palettes.
func _update_palette() -> void:
	_palette_texture.update(_document.get_palette())
	var palettes: Array[Palette] = _document.get_palettes()
	for palette: Palette in _textures.keys():
		if not palettes.has(palette):
			_textures.erase(palette)
	for palette: Palette in palettes:
		if _textures.has(palette):
			_textures[palette].update(palette)
		else:
			_textures[palette] = PaletteTexture.new(palette)
	refresh_cycling()


static func _make_checker(square: int) -> ImageTexture:
	var picture: Image = Image.create_empty(square * 2, square * 2, false, Image.FORMAT_RGB8)
	picture.fill(CHECKER_LIGHT)
	picture.fill_rect(Rect2i(square, 0, square, square), CHECKER_DARK)
	picture.fill_rect(Rect2i(0, square, square, square), CHECKER_DARK)
	return ImageTexture.create_from_image(picture)
