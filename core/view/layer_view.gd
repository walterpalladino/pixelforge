class_name LayerView
extends TextureRect
## Shows one layer. It only displays: tools change the Layer, and this view
## uploads the layer's picture when told it changed.
##
## Each view has its own ShaderMaterial, so cycling uniforms are per layer, while
## the palette texture is shared by all of them. Uploads are gathered and done at
## most once per frame, however many stroke segments arrive in between.
## Reference layers show their truecolour picture instead, without the shader.

const SHADER: Shader = preload("res://core/view/layer.gdshader")
const MAX_RANGES: int = CycleRangeSet.MAX_RANGES

var layer: Layer:
	get:
		return _layer
## Whether an upload is waiting for the end of the frame.
var upload_pending: bool:
	get:
		return _upload_pending

var _layer: Layer
var _pixels: ImageTexture = ImageTexture.new()
var _reference: ImageTexture = ImageTexture.new()
var _shader_material: ShaderMaterial = ShaderMaterial.new()
var _upload_pending: bool = false
var _tiles: int = 1


func _init(shown: Layer, palette: PaletteTexture) -> void:
	_layer = shown
	name = "LayerView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shader_material.shader = SHADER
	set_palettes(palette.texture, palette.texture, 0)
	clear_cycling()
	_pixels.set_image(_layer.get_image())
	_layer.pixels_changed.connect(_on_pixels_changed)
	_layer.properties_changed.connect(_apply_properties)
	_apply_properties()


## Stops listening to the layer; call before freeing the view.
func detach() -> void:
	if _layer.pixels_changed.is_connected(_on_pixels_changed):
		_layer.pixels_changed.disconnect(_on_pixels_changed)
		_layer.properties_changed.disconnect(_apply_properties)


## Uploads now if an upload is waiting.
func flush() -> void:
	if not _upload_pending:
		return
	_upload_pending = false
	var picture: Image = _layer.get_image()
	if Vector2i(_pixels.get_size()) == picture.get_size():
		_pixels.update(picture)
	else:
		_pixels.set_image(picture)


## The palettes the shader mixes, by a whole weight: 0 shows `current` only,
## CycleMath.WEIGHT_ONE `next` only.
func set_palettes(current: Texture2D, next: Texture2D, weight: int) -> void:
	_shader_material.set_shader_parameter("palette_a", current)
	_shader_material.set_shader_parameter("palette_b", next)
	_shader_material.set_shader_parameter("palette_weight", clampi(weight, 0, CycleMath.WEIGHT_ONE))


## Sets the cycling uniforms, one entry per range, at most eight. `weights` are
## the Smooth blends towards the next step, 0 to CycleMath.WEIGHT_ONE.
func set_cycling(starts: PackedInt32Array, ends: PackedInt32Array, offsets: PackedInt32Array,
		next_offsets: PackedInt32Array, weights: PackedInt32Array) -> void:
	var count: int = mini(MAX_RANGES, starts.size())
	_shader_material.set_shader_parameter("range_count", count)
	_shader_material.set_shader_parameter("range_start", _padded_ints(starts))
	_shader_material.set_shader_parameter("range_end", _padded_ints(ends))
	_shader_material.set_shader_parameter("range_offset", _padded_ints(offsets))
	_shader_material.set_shader_parameter("range_next_offset", _padded_ints(next_offsets))
	_shader_material.set_shader_parameter("range_weight", _padded_ints(weights))


## Sets the cycling uniforms from CycleMath.
func show_cycling(uniforms: CycleMath.Uniforms) -> void:
	set_cycling(uniforms.starts, uniforms.ends, uniforms.offsets, uniforms.next_offsets, uniforms.weights)


## No cycling: every index shows its own colour.
func clear_cycling() -> void:
	set_cycling(PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array(),
		PackedInt32Array())


## Repeats the picture `count` × `count` times (3 in tile mode). Reference pictures
## are not repeated: they cover the middle tile only.
func set_tiles(count: int) -> void:
	_tiles = maxi(1, count)
	_shader_material.set_shader_parameter("tiles", _tiles)
	_apply_properties()


func get_shader_material() -> ShaderMaterial:
	return _shader_material


func _on_pixels_changed(_rect: Rect2i) -> void:
	# The whole picture is uploaded: at 640×480 that is 600 KB, cheap once per frame.
	if not _upload_pending:
		_upload_pending = true
		flush.call_deferred()


func _apply_properties() -> void:
	name = "LayerView %s" % _layer.name
	visible = _layer.visible
	if _layer.kind == Layer.Kind.REFERENCE:
		material = null
		stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if _layer.reference_image != null:
			_reference.set_image(_layer.reference_image)
			texture = _reference
		else:
			texture = null
		self_modulate = Color(1.0, 1.0, 1.0, _layer.reference_opacity)
		var middle: float = floorf(_tiles / 2.0) / _tiles
		_set_anchors(middle, middle + 1.0 / _tiles)
	else:
		_set_anchors(0.0, 1.0)
		material = _shader_material
		stretch_mode = TextureRect.STRETCH_SCALE
		texture = _pixels
		self_modulate = Color.WHITE


func _set_anchors(near: float, far: float) -> void:
	anchor_left = near
	anchor_top = near
	anchor_right = far
	anchor_bottom = far
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0


static func _padded_ints(values: PackedInt32Array) -> PackedInt32Array:
	var padded: PackedInt32Array = values.duplicate()
	padded.resize(MAX_RANGES)
	return padded
