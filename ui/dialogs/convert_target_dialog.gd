class_name ConvertTargetDialog
extends ConfirmationDialog
## Image > Target on a picture that does not suit the target yet (M7-06): offers
## to convert it (EditorSession.convert_to_target()), asking how to fit another
## size and whether to flatten the layers, or to set the target only, leaving the
## pixels as they are (only when the size already matches).

signal convert_requested(fit: TargetConvert.Fit, flatten: bool, dithering: ColorMapper.Dithering, prepare: bool)
signal target_only_requested

const TARGET_ONLY: StringName = &"target_only"

var _question: Label = Label.new()
var _size_label: Label = Label.new()
var _fit: OptionButton = OptionButton.new()
var _layers_label: Label = Label.new()
var _layers: OptionButton = OptionButton.new()
var _layers_note: Label = Label.new()
var _dithering: OptionButton = OptionButton.new()
var _prepare: CheckBox = CheckBox.new()
var _target_only: Button = null


func _init() -> void:
	title = "Convert to Target"
	ok_button_text = "Convert"
	var column: VBoxContainer = VBoxContainer.new()
	_question.name = "Question"
	column.add_child(_question)
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	_size_label.name = "SizeLabel"
	form.add_child(_size_label)
	_fit.name = "Fit"
	_fit.add_item("Scale to fit", TargetConvert.Fit.SCALE_TO_FIT)
	_fit.add_item("Stretch to fill", TargetConvert.Fit.STRETCH)
	_fit.add_item("Crop or pad, centred", TargetConvert.Fit.CROP)
	form.add_child(_fit)
	_layers_label.text = "Layers"
	form.add_child(_layers_label)
	_layers.name = "Layers"
	_layers.add_item("Flatten into one", 1)
	_layers.add_item("Keep layers", 0)
	form.add_child(_layers)
	var dither_label: Label = Label.new()
	dither_label.text = "Dithering"
	form.add_child(dither_label)
	_dithering.name = "Dithering"
	for at: int in ColorMapper.DITHERING_NAMES.size():
		_dithering.add_item(ColorMapper.DITHERING_NAMES[at], at)
	_dithering.tooltip_text = "Mix each cell's colours in a pattern to stand for the colours between them."
	form.add_child(_dithering)
	form.add_child(Control.new())
	_prepare.name = "Prepare"
	_prepare.text = "Prepare for dithering"
	_prepare.button_pressed = true
	_prepare.tooltip_text = "Before dithering: shrink the picture smoothly, contrast up %d %% and saturation up %d %%, so the few colours keep edges readable." \
		% [roundi(PicturePrep.CONTRAST * 100.0), roundi(PicturePrep.SATURATION * 100.0)]
	form.add_child(_prepare)
	_dithering.item_selected.connect(func(_at: int) -> void: _update_prepare())
	column.add_child(form)
	_layers_note.name = "LayersNote"
	_layers_note.text = "Kept layers show the same picture, but cells can break again when they are edited apart."
	_layers_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_layers_note.custom_minimum_size.x = 420.0
	column.add_child(_layers_note)
	for line: String in ["Each cell takes the colours that match its pixels best,",
			"and every pixel the nearest of them. One undo step."]:
		var note: Label = Label.new()
		note.text = line
		column.add_child(note)
	add_child(column)
	_target_only = add_button("Set Target Only", true, TARGET_ONLY)
	_target_only.name = "TargetOnly"
	custom_action.connect(func(action: StringName) -> void:
		if action == TARGET_ONLY:
			hide()
			target_only_requested.emit())
	confirmed.connect(func() -> void: convert_requested.emit(get_fit(), get_flatten(), get_dithering(), get_prepare()))
	_update_prepare()


## Shows the question for converting a `from` picture with `layer_count` layers
## (not counting Reference layers) to `description` of size `to`.
func prepare(description: String, from: Vector2i, to: Vector2i, layer_count: int) -> void:
	_question.text = "Convert the picture to %s?" % description
	var resize: bool = from != to
	_size_label.text = "%d×%d to %d×%d" % [from.x, from.y, to.x, to.y]
	_size_label.visible = resize
	_fit.visible = resize
	var several: bool = layer_count > 1
	_layers_label.visible = several
	_layers.visible = several
	_layers_note.visible = several
	_target_only.disabled = resize
	_target_only.tooltip_text = "The canvas must already have the screen's size." if resize else ""
	reset_size()


func get_fit() -> TargetConvert.Fit:
	return _fit.get_selected_id() as TargetConvert.Fit


func set_fit(fit: TargetConvert.Fit) -> void:
	_fit.select(_fit.get_item_index(fit))


func get_flatten() -> bool:
	return _layers.get_selected_id() == 1


func set_flatten(on: bool) -> void:
	_layers.select(_layers.get_item_index(1 if on else 0))


## Kept from one conversion to the next.
func get_dithering() -> ColorMapper.Dithering:
	return _dithering.get_selected_id() as ColorMapper.Dithering


func set_dithering(dithering: ColorMapper.Dithering) -> void:
	_dithering.select(_dithering.get_item_index(dithering))
	_update_prepare()


## Whether the picture is prepared for dithering (only with dithering).
func get_prepare() -> bool:
	return _prepare.button_pressed and get_dithering() != ColorMapper.Dithering.NONE


func set_prepare(prepare: bool) -> void:
	_prepare.button_pressed = prepare


func _update_prepare() -> void:
	_prepare.disabled = get_dithering() == ColorMapper.Dithering.NONE


func is_target_only_allowed() -> bool:
	return not _target_only.disabled
