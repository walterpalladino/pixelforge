class_name TruecolorImportDialog
extends ConfirmationDialog
## Turns a truecolour picture into indices (M5-15): map it to the current
## palette, or generate a palette for it (keeping the current palette's first
## entries if asked), with or without dithering, into a new document or a new
## layer. The before and after pictures update shortly after each change. The
## palette always comes from the whole picture; pictures over PREVIEW_PIXELS are
## mapped at a reduced size for the preview, and in full on OK (dithering a big
## picture takes seconds). Smaller pictures show exactly what OK places.
##
## A new layer can only add colours after the palette's own entries (so the
## other layers keep theirs): its "Generate" keeps the whole palette and fills
## the free entries, and is off when the palette is full or locked.

## Size of each preview, in UI pixels before scaling.
const PREVIEW_SIZE: Vector2 = Vector2(192.0, 120.0)
## Width of the column with the settings, the palette and the notes.
const SIDE_WIDTH: float = 288.0
## Seconds after the last change before the preview is worked out again.
const SETTLE_SECONDS: float = 0.15
## Pictures with more pixels are previewed at a reduced size.
const PREVIEW_PIXELS: int = 320 * 256

var _session: EditorSession = null
var _picture: Image = null
## `_picture`, or a reduced copy of it when it is big.
var _shown: Image = null
var _title: String = ""
var _conversion: PictureImport.Conversion = null
var _mode: OptionButton = OptionButton.new()
var _count: SpinBox = SpinBox.new()
var _keep: SpinBox = SpinBox.new()
var _dithering: OptionButton = OptionButton.new()
var _target: OptionButton = OptionButton.new()
var _before: TextureRect = TextureRect.new()
var _after: TextureRect = TextureRect.new()
var _swatches: SwatchStrip = SwatchStrip.new()
var _about: Label = Label.new()
var _timer: Timer = Timer.new()


func _init() -> void:
	title = "Import Truecolour Picture"
	ok_button_text = "Import"
	var sides: HBoxContainer = HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	add_child(sides)
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(SIDE_WIDTH, 0.0)
	sides.add_child(column)
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	column.add_child(form)
	for at: int in PictureImport.MODE_NAMES.size():
		_mode.add_item(PictureImport.MODE_NAMES[at], at)
	for at: int in ColorMapper.DITHERING_NAMES.size():
		_dithering.add_item(ColorMapper.DITHERING_NAMES[at], at)
	for at: int in PictureImport.TARGET_NAMES.size():
		_target.add_item(PictureImport.TARGET_NAMES[at], at)
	_count.min_value = Palette.MIN_SIZE
	_count.max_value = Palette.MAX_SIZE
	_count.rounded = true
	_count.value = Palette.MAX_SIZE
	_keep.min_value = 0
	_keep.max_value = Palette.MAX_SIZE
	_keep.rounded = true
	_keep.tooltip_text = "Entries 0 to N - 1 of the current palette stay as they are; the rest are generated."
	_add_row(form, "Into", _target)
	_add_row(form, "Colours from", _mode)
	_add_row(form, "Colours", _count)
	_add_row(form, "Keep first entries", _keep)
	_add_row(form, "Dithering", _dithering)
	var previews: VBoxContainer = VBoxContainer.new()
	sides.add_child(previews)
	for preview: TextureRect in [_before, _after]:
		preview.custom_minimum_size = PREVIEW_SIZE
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		previews.add_child(preview)
	_before.name = "Before"
	_after.name = "After"
	_swatches.columns = 32
	_swatches.cell = Vector2(SIDE_WIDTH / 32.0, SIDE_WIDTH / 32.0)
	column.add_child(_swatches)
	_about.name = "About"
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size = Vector2(SIDE_WIDTH, 0.0)
	column.add_child(_about)
	_timer.one_shot = true
	_timer.wait_time = SETTLE_SECONDS
	_timer.timeout.connect(refresh)
	add_child(_timer)
	_target.item_selected.connect(func(_at: int) -> void: _changed())
	_mode.item_selected.connect(func(_at: int) -> void: _changed())
	_dithering.item_selected.connect(func(_at: int) -> void: _changed())
	_count.value_changed.connect(func(_value: float) -> void: _changed())
	_keep.value_changed.connect(func(_value: float) -> void: _changed())


func set_session(session: EditorSession) -> void:
	_session = session


## Shows a picture to import, into a new document or layer to start with.
func prepare(picture: Image, picture_title: String, target: PictureImport.Target) -> void:
	_picture = picture.duplicate() as Image
	_picture.convert(Image.FORMAT_RGBA8)
	_title = picture_title
	_shown = _picture
	var pixels: int = _picture.get_width() * _picture.get_height()
	if pixels > PREVIEW_PIXELS:
		var scale: float = sqrt(float(PREVIEW_PIXELS) / pixels)
		_shown = _picture.duplicate() as Image
		_shown.resize(maxi(1, roundi(_picture.get_width() * scale)), maxi(1, roundi(_picture.get_height() * scale)),
			Image.INTERPOLATE_NEAREST)
	_before.texture = ImageTexture.create_from_image(_shown)
	_target.select(target)
	_mode.select(PictureImport.Mode.MAP if target == PictureImport.Target.LAYER else PictureImport.Mode.GENERATE)
	_keep.set_value_no_signal(0)
	_count.set_value_no_signal(Palette.MAX_SIZE)
	refresh()


func set_options(options: PictureImport.Options) -> void:
	_target.select(options.target)
	_mode.select(options.mode)
	_count.set_value_no_signal(options.count)
	_keep.set_value_no_signal(options.keep)
	_dithering.select(options.dithering)
	refresh()


## The options as the controls show them (after their limits are applied).
func get_options() -> PictureImport.Options:
	var options: PictureImport.Options = PictureImport.Options.new()
	options.target = _target.selected as PictureImport.Target
	options.mode = _mode.selected as PictureImport.Mode
	options.count = roundi(_count.value)
	options.keep = roundi(_keep.value)
	options.dithering = _dithering.selected as ColorMapper.Dithering
	return options


func picture_title() -> String:
	return _title


## What the preview shows (the reduced picture when it is big).
func get_conversion() -> PictureImport.Conversion:
	return _conversion


func is_reduced() -> bool:
	return _shown != _picture


func is_generate_allowed() -> bool:
	return not _mode.is_item_disabled(PictureImport.Mode.GENERATE)


## Works out the after picture now.
func refresh() -> void:
	_timer.stop()
	if _picture == null or _session == null:
		return
	_apply_limits()
	var palette: Palette = _session.document.get_palette()
	var options: PictureImport.Options = get_options()
	var chosen: PictureImport.Conversion = PictureImport.choose_colors(_picture, options, palette.get_colors(),
		palette.bit_depth)
	_conversion = PictureImport.map_picture(_shown, chosen.picture.colors, options.dithering, chosen.warnings)
	_after.texture = ImageTexture.create_from_image(_conversion.picture.to_rgba())
	_swatches.colors = _conversion.picture.colors
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%d × %d pixels, %d colours in the palette." \
		% [_picture.get_width(), _picture.get_height(), _conversion.picture.colors.size()])
	if is_reduced():
		lines.append("The preview is at a reduced size; the picture is converted in full on Import.")
	if get_options().target == PictureImport.Target.LAYER:
		var canvas: Vector2i = _session.document.size
		if _picture.get_width() > canvas.x or _picture.get_height() > canvas.y:
			lines.append("The picture is bigger than the canvas (%d × %d): its right and bottom edges are cut off." \
				% [canvas.x, canvas.y])
		if not is_generate_allowed():
			lines.append("The palette is %s, so the layer is mapped to it." % ("locked" if palette.locked else "full"))
	lines.append_array(PackedStringArray(_conversion.warnings))
	_about.text = "\n".join(lines)


## Places the picture as shown. Returns what went wrong, or "".
func apply() -> String:
	if _conversion == null or _timer.time_left > 0.0:
		refresh()
	if _conversion == null:
		return "There is no picture to import."
	var placed: PictureImport.Conversion = _conversion
	if is_reduced():
		placed = PictureImport.map_picture(_picture, _conversion.picture.colors, get_options().dithering,
			_conversion.warnings)
	return _session.place_conversion(placed, get_options().target, _title)


func _changed() -> void:
	if is_inside_tree():
		_timer.start()
	else:
		refresh()


## Keeps the controls within what the target allows.
func _apply_limits() -> void:
	var palette: Palette = _session.document.get_palette()
	var layer: bool = _target.selected == PictureImport.Target.LAYER
	var can_generate: bool = not layer or (not palette.locked and palette.size() < Palette.MAX_SIZE)
	_mode.set_item_disabled(PictureImport.Mode.GENERATE, not can_generate)
	if not can_generate:
		_mode.select(PictureImport.Mode.MAP)
	var generate: bool = _mode.selected == PictureImport.Mode.GENERATE
	_keep.editable = generate and not layer
	_count.editable = generate
	_keep.max_value = palette.size()
	_keep.set_value_no_signal(float(palette.size()) if layer else minf(_keep.value, palette.size()))
	_count.min_value = maxf(Palette.MIN_SIZE, _keep.value + (1.0 if layer and generate else 0.0))
	_count.set_value_no_signal(maxf(_count.value, _count.min_value))


static func _add_row(form: GridContainer, text: String, control: Control) -> void:
	var label: Label = Label.new()
	label.text = text
	form.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(control)
