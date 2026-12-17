class_name Document
extends RefCounted
## One indexed image: its size, palettes, layers and cycle ranges.
##
## Layers are stored bottom first: layer 0 is drawn first, so the list order is the
## stacking order (and the child order of the canvas view). Every change to the
## content marks the document dirty; saving clears it with mark_saved().

signal layers_changed
signal layer_pixels_changed(layer: Layer, rect: Rect2i)
signal layer_properties_changed(layer: Layer)
signal layer_ranges_changed(layer: Layer)
## A palette was edited, added or removed, or the active palette changed.
signal palette_changed
## The document's own cycle ranges changed.
signal ranges_changed
## The palette blend timeline (time of day) changed.
signal blend_changed
## Pixel aspect, preset, background, primary or secondary index changed.
signal properties_changed
signal dirty_changed(dirty: bool)
## The canvas was resized or rotated: every layer has the new size.
signal size_changed(size: Vector2i)

const MIN_SIDE: int = 8
const MAX_SIDE: int = 1024
const MAX_LAYERS: int = 32
const MIN_PIXEL_ASPECT: float = 0.25
const MAX_PIXEL_ASPECT: float = 4.0
const DEFAULT_SIZE: Vector2i = Vector2i(320, 200)
const MAX_PALETTES: int = 64
## The bit of a target flag byte that makes a cell flash (ZX Spectrum FLASH).
const FLAG_FLASH: int = 1

## Changed only by set_canvas(), which resizes every layer at once.
var size: Vector2i:
	get:
		return _size
## Width over height of one pixel on screen. A display setting only: the data is
## always a square grid.
var pixel_aspect: float = 1.0:
	set(value):
		var clamped: float = clampf(value, MIN_PIXEL_ASPECT, MAX_PIXEL_ASPECT)
		if clamped != pixel_aspect:
			pixel_aspect = clamped
			_on_properties_changed(true)
## The preset the document was made from, or empty for a custom size.
var preset_id: StringName = &"":
	set(value):
		if value != preset_id:
			preset_id = value
			_on_properties_changed(true)
## The retro target the document is made for (M7-01): profile, mode and screen
## ids, all empty for none. Set with set_target(). Only ids, so the model needs no
## profiles: core/targets says what they mean (TargetProfiles.choice_of()).
var target_profile: StringName:
	get:
		return _target_profile
var target_mode: StringName:
	get:
		return _target_mode
var target_screen: StringName:
	get:
		return _target_screen
## Flags the target keeps per cell (M7-07), one byte per cell of `target_flag_cell`
## pixels, row by row (see flag_grid()); empty for none. Bit FLAG_FLASH is the ZX
## Spectrum's FLASH. Set with set_target_flags().
var target_flags: PackedByteArray:
	get:
		return _target_flags.duplicate()
var target_flag_cell: Vector2i:
	get:
		return _target_flag_cell
## The index exports use for transparent pixels where a format has no transparency.
var background_index: int = 0:
	set(value):
		var clamped: int = _clamped_index(value)
		if clamped != background_index:
			background_index = clamped
			_on_properties_changed(true)
## Painted with the left mouse button.
var primary_index: int = 1:
	set(value):
		var clamped: int = _clamped_index(value)
		if clamped != primary_index:
			primary_index = clamped
			_on_properties_changed(false)
## Painted with the right mouse button.
var secondary_index: int = 0:
	set(value):
		var clamped: int = _clamped_index(value)
		if clamped != secondary_index:
			secondary_index = clamped
			_on_properties_changed(false)
## Which of the palettes is shown and edited.
var active_palette: int:
	get:
		return _active_palette
	set(value):
		var clamped: int = clampi(value, 0, _palettes.size() - 1)
		if clamped != _active_palette:
			_active_palette = clamped
			_on_palette_changed()
## The document-level cycle ranges, used by layers with use_document_ranges.
var cycle_ranges: CycleRangeSet:
	get:
		return _cycle_ranges
## The palette blend timeline (time of day) over the document's palettes.
var palette_blend: PaletteBlend:
	get:
		return _palette_blend
## Where the document was last saved or opened from; empty if never saved.
var file_path: String = ""
var dirty: bool:
	get:
		return _dirty

var _size: Vector2i
var _palettes: Array[Palette] = []
var _active_palette: int = 0
var _layers: Array[Layer] = []
var _cycle_ranges: CycleRangeSet = CycleRangeSet.new()
var _palette_blend: PaletteBlend = PaletteBlend.new()
## Font files kept in the document, by id (D-05).
var _fonts: Dictionary[String, EmbeddedFont] = {}
var _dirty: bool = false
var _target_profile: StringName = &""
var _target_mode: StringName = &""
var _target_screen: StringName = &""
var _target_flags: PackedByteArray = PackedByteArray()
var _target_flag_cell: Vector2i = Vector2i.ZERO
## The callables connected to each layer's signals, to disconnect them again.
var _layer_links: Dictionary[Layer, Array] = {}


## An empty document with no layers. Use create() for a new document to draw on.
func _init(canvas_size: Vector2i = DEFAULT_SIZE, palette: Palette = null) -> void:
	_size = clamp_size(canvas_size)
	_add_palette_silently(palette if palette != null else Palette.grayscale(16))
	_cycle_ranges.changed.connect(_on_ranges_changed)
	_palette_blend.changed.connect(_on_blend_changed)


## A new document with one Pixel layer named "Background".
static func create(canvas_size: Vector2i = DEFAULT_SIZE, palette: Palette = null) -> Document:
	var document: Document = Document.new(canvas_size, palette)
	document.add_layer(document.new_layer("Background"))
	document.mark_saved("")
	return document


static func is_valid_size(canvas_size: Vector2i) -> bool:
	return canvas_size == clamp_size(canvas_size)


static func clamp_size(canvas_size: Vector2i) -> Vector2i:
	return canvas_size.clamp(Vector2i(MIN_SIDE, MIN_SIDE), Vector2i(MAX_SIDE, MAX_SIDE))


# Palettes ---------------------------------------------------------------------

## The active palette.
func get_palette() -> Palette:
	return _palettes[_active_palette]


func palette_count() -> int:
	return _palettes.size()


func get_palette_at(at: int) -> Palette:
	return _palettes[at]


## The palettes, in order. Editing the list does not change the document.
func get_palettes() -> Array[Palette]:
	return _palettes.duplicate()


func index_of_palette(palette: Palette) -> int:
	return _palettes.find(palette)


## Adds a named palette, for palette blending (for example Day, Dusk, Night).
func add_palette(palette: Palette) -> bool:
	if palette == null or _palettes.has(palette) or _palettes.size() >= MAX_PALETTES:
		return false
	_add_palette_silently(palette)
	_on_palette_changed()
	return true


## The palette taken out, or null. The last palette cannot be removed.
func remove_palette(at: int) -> Palette:
	if _palettes.size() <= 1 or at < 0 or at >= _palettes.size():
		return null
	var palette: Palette = _palettes[at]
	_palettes.remove_at(at)
	palette.changed.disconnect(_on_palette_changed)
	if _active_palette >= _palettes.size() or _active_palette > at:
		_active_palette = maxi(0, _active_palette - 1)
	_palette_blend.remove_palette(palette)
	_on_palette_changed()
	return palette


## Replaces the palette list and the active palette in one step (for palette
## operations and their undo). Blend stops of palettes left out are dropped.
## Refused when the list is empty, too long or repeats a palette.
func set_palettes(palettes: Array[Palette], active: int) -> bool:
	if palettes.is_empty() or palettes.size() > MAX_PALETTES:
		return false
	for at: int in palettes.size():
		if palettes[at] == null or palettes.find(palettes[at]) != at:
			return false
	for palette: Palette in _palettes:
		if not palettes.has(palette):
			palette.changed.disconnect(_on_palette_changed)
			_palette_blend.remove_palette(palette)
	for palette: Palette in palettes:
		if not _palettes.has(palette):
			palette.changed.connect(_on_palette_changed)
	_palettes = palettes.duplicate()
	_active_palette = clampi(active, 0, _palettes.size() - 1)
	_on_palette_changed()
	return true


# Layers -----------------------------------------------------------------------

func layer_count() -> int:
	return _layers.size()


func get_layer(at: int) -> Layer:
	return _layers[at]


## The layers, bottom first. Editing the list does not change the document.
func get_layers() -> Array[Layer]:
	return _layers.duplicate()


func index_of(layer: Layer) -> int:
	return _layers.find(layer)


func is_full() -> bool:
	return _layers.size() >= MAX_LAYERS


## A layer of the document's size, not yet added.
func new_layer(layer_name: String = "Layer", kind: Layer.Kind = Layer.Kind.PIXEL) -> Layer:
	return Layer.new(_size, layer_name, kind)


## Whether the layer was added: refused when the document is full, the layer is a
## different size or already in the document. `at` = -1 puts it on top.
func add_layer(layer: Layer, at: int = -1) -> bool:
	if layer == null or is_full() or layer.get_size() != _size or _layers.has(layer):
		return false
	_layers.insert(_layers.size() if at < 0 else mini(at, _layers.size()), layer)
	_link(layer)
	_on_layers_changed()
	return true


## The layer taken out, or null if `at` is out of bounds.
func remove_layer(at: int) -> Layer:
	if at < 0 or at >= _layers.size():
		return null
	var layer: Layer = _layers[at]
	_layers.remove_at(at)
	_unlink(layer)
	_on_layers_changed()
	return layer


func move_layer(from: int, to: int) -> bool:
	if from < 0 or from >= _layers.size() or to < 0 or to >= _layers.size():
		return false
	if from != to:
		var layer: Layer = _layers[from]
		_layers.remove_at(from)
		_layers.insert(to, layer)
		_on_layers_changed()
	return true


## Replaces the layer list in one step (for layer operations and their undo):
## layers may be added, removed and reordered at once. Refused when there are more
## than MAX_LAYERS, a layer repeats, or one is not the document's size.
func set_layers(layers: Array[Layer]) -> bool:
	if layers.size() > MAX_LAYERS:
		return false
	for at: int in layers.size():
		var layer: Layer = layers[at]
		if layer == null or layer.get_size() != _size or layers.find(layer) != at:
			return false
	for layer: Layer in _layers:
		if not layers.has(layer):
			_unlink(layer)
	for layer: Layer in layers:
		if not _layers.has(layer):
			_link(layer)
	_layers = layers.duplicate()
	_on_layers_changed()
	return true


## Gives the canvas a new size, with one new picture per layer (bottom first, RG8,
## all of `canvas_size`). For canvas operations and their undo. Whether it was done.
func set_canvas(canvas_size: Vector2i, pictures: Array[Image]) -> bool:
	if not is_valid_size(canvas_size) or pictures.size() != _layers.size():
		return false
	for picture: Image in pictures:
		if picture == null or picture.get_size() != canvas_size or picture.get_format() != IndexImage.FORMAT:
			return false
	var resized: bool = canvas_size != _size
	_size = canvas_size
	for at: int in _layers.size():
		_layers[at]._replace_image(pictures[at])
	if resized and not _target_flags.is_empty():
		# The cells moved: their flags no longer fit (CanvasCommand restores them).
		_target_flags = PackedByteArray()
		_target_flag_cell = Vector2i.ZERO
	if resized:
		size_changed.emit(_size)
	mark_dirty()
	return true


# Embedded fonts -----------------------------------------------------------------

## Keeps a font file in the document. One with the same id is kept once. Whether
## it was new.
func add_font(font: EmbeddedFont) -> bool:
	if font == null or font.id.is_empty() or _fonts.has(font.id):
		return false
	_fonts[font.id] = font
	mark_dirty()
	return true


func remove_font(font_id: String) -> void:
	if _fonts.erase(font_id):
		mark_dirty()


## The embedded font with this id, or null.
func get_font(font_id: String) -> EmbeddedFont:
	return _fonts.get(font_id, null)


## The embedded fonts, in the order they were added.
func get_fonts() -> Array[EmbeddedFont]:
	var found: Array[EmbeddedFont] = []
	found.assign(_fonts.values())
	return found


# Dirty state ------------------------------------------------------------------

## Makes the document follow a target, or none when `profile_id` is empty.
func set_target(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> void:
	if profile_id.is_empty():
		mode_id = &""
		screen_id = &""
	if profile_id == _target_profile and mode_id == _target_mode and screen_id == _target_screen:
		return
	_target_profile = profile_id
	_target_mode = mode_id
	_target_screen = screen_id
	_on_properties_changed(true)


func has_target() -> bool:
	return not _target_profile.is_empty()


## The columns and rows of cells of `cell` pixels over the canvas (a last, partial
## cell counts).
func flag_grid(cell: Vector2i) -> Vector2i:
	if cell.x <= 0 or cell.y <= 0:
		return Vector2i.ZERO
	return Vector2i(ceili(float(_size.x) / cell.x), ceili(float(_size.y) / cell.y))


## Keeps per-cell flags for cells of `cell` pixels: one byte per cell of
## flag_grid(cell), row by row. Empty `flags` (or all zero) keeps none. Refused
## (false) when the count does not match the grid.
func set_target_flags(cell: Vector2i, flags: PackedByteArray) -> bool:
	var kept: PackedByteArray = flags
	var kept_cell: Vector2i = cell
	if flags.count(0) == flags.size():
		kept = PackedByteArray()
		kept_cell = Vector2i.ZERO
	else:
		var grid: Vector2i = flag_grid(cell)
		if flags.size() != grid.x * grid.y:
			return false
	if kept == _target_flags and kept_cell == _target_flag_cell:
		return true
	_target_flags = kept.duplicate()
	_target_flag_cell = kept_cell
	_on_properties_changed(true)
	return true


## The flags of the cell of `target_flag_cell` holding `pixel` (0 for none).
func flags_at(pixel: Vector2i) -> int:
	if _target_flags.is_empty() or not Rect2i(Vector2i.ZERO, _size).has_point(pixel):
		return 0
	var grid: Vector2i = flag_grid(_target_flag_cell)
	return _target_flags[floori(float(pixel.y) / _target_flag_cell.y) * grid.x + floori(float(pixel.x) / _target_flag_cell.x)]


func mark_dirty() -> void:
	if not _dirty:
		_dirty = true
		dirty_changed.emit(true)


## After saving to, or opening from, `path`.
func mark_saved(path: String) -> void:
	file_path = path
	if _dirty:
		_dirty = false
		dirty_changed.emit(false)


# Private ----------------------------------------------------------------------

func _clamped_index(index: int) -> int:
	return clampi(index, 0, get_palette().size() - 1)


func _add_palette_silently(palette: Palette) -> void:
	_palettes.append(palette)
	palette.changed.connect(_on_palette_changed)


## Bound methods rather than lambdas: a lambda using self would hold the document
## and keep it alive through its own layers.
func _link(layer: Layer) -> void:
	var on_pixels: Callable = _on_layer_pixels_changed.bind(layer)
	var on_properties: Callable = _on_layer_properties_changed.bind(layer)
	var on_ranges: Callable = _on_layer_ranges_changed.bind(layer)
	layer.pixels_changed.connect(on_pixels)
	layer.properties_changed.connect(on_properties)
	layer.ranges_changed.connect(on_ranges)
	_layer_links[layer] = [on_pixels, on_properties, on_ranges]


func _unlink(layer: Layer) -> void:
	var links: Array = _layer_links[layer]
	var on_pixels: Callable = links[0]
	var on_properties: Callable = links[1]
	var on_ranges: Callable = links[2]
	layer.pixels_changed.disconnect(on_pixels)
	layer.properties_changed.disconnect(on_properties)
	layer.ranges_changed.disconnect(on_ranges)
	_layer_links.erase(layer)


func _on_layer_pixels_changed(rect: Rect2i, layer: Layer) -> void:
	mark_dirty()
	layer_pixels_changed.emit(layer, rect)


func _on_layer_properties_changed(layer: Layer) -> void:
	mark_dirty()
	layer_properties_changed.emit(layer)


func _on_layer_ranges_changed(layer: Layer) -> void:
	mark_dirty()
	layer_ranges_changed.emit(layer)


func _on_layers_changed() -> void:
	mark_dirty()
	layers_changed.emit()


func _on_palette_changed() -> void:
	# The palette may have shrunk below the indices in use.
	var top: int = get_palette().size() - 1
	background_index = mini(background_index, top)
	primary_index = mini(primary_index, top)
	secondary_index = mini(secondary_index, top)
	mark_dirty()
	palette_changed.emit()


func _on_ranges_changed() -> void:
	mark_dirty()
	ranges_changed.emit()


func _on_blend_changed() -> void:
	mark_dirty()
	blend_changed.emit()


## `content` says whether the change is saved with the document and so makes it dirty.
func _on_properties_changed(content: bool) -> void:
	if content:
		mark_dirty()
	properties_changed.emit()
