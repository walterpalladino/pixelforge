class_name NewDocumentDialog
extends ConfirmationDialog
## Asks for the size and palette of a new document: a preset or a custom width
## and height, and the default greys or a built-in palette. Choosing a preset
## suggests the palette that suits it (for example C64 Pepto for the C64 sizes).

## `preset` is null for a custom size, `palette` null for the default greys.
signal create_requested(size: Vector2i, preset: CanvasPreset, palette: Palette)

## Item id of the Custom entry; presets use their position in the list.
## (OptionButton treats -1 as "no id", so it cannot be used here.)
const CUSTOM: int = 1000
const DEFAULT_PALETTE: int = 1000

var _presets: Array[CanvasPreset] = CanvasPreset.all()
var _choice: OptionButton = OptionButton.new()
var _width: SpinBox = SpinBox.new()
var _height: SpinBox = SpinBox.new()
var _builtins: Array[BuiltinPalettes.Entry] = BuiltinPalettes.all()
## Item ids are positions in `_builtins`, or DEFAULT_PALETTE.
var _palette_choice: OptionButton = OptionButton.new()
## Set while the dialog itself changes the spin boxes.
var _updating: bool = false


func _init() -> void:
	title = "New Document"
	ok_button_text = "Create"
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	form.add_child(_label("Preset"))
	form.add_child(_choice)
	form.add_child(_label("Width"))
	form.add_child(_width)
	form.add_child(_label("Height"))
	form.add_child(_height)
	form.add_child(_label("Palette"))
	form.add_child(_palette_choice)
	add_child(form)
	_choice.add_item("Custom", CUSTOM)
	var group: int = -1
	for at: int in _presets.size():
		var preset: CanvasPreset = _presets[at]
		if preset.group != group:
			group = preset.group
			_choice.add_separator("Low resolution" if group == CanvasPreset.Group.LOW else "Medium resolution")
		_choice.add_item("%s — %d×%d" % [preset.label, preset.size.x, preset.size.y], at)
	for spin: SpinBox in [_width, _height]:
		spin.min_value = Document.MIN_SIDE
		spin.max_value = Document.MAX_SIDE
		spin.rounded = true
		spin.suffix = "px"
		spin.value_changed.connect(_on_size_edited)
	_palette_choice.add_item("Greys 16 (default)", DEFAULT_PALETTE)
	_palette_choice.add_separator("Built-in")
	for at: int in _builtins.size():
		_palette_choice.add_item("%s (%d)" % [_builtins[at].label, _palette_size(_builtins[at])], at)
	_choice.item_selected.connect(_on_choice_selected)
	confirmed.connect(_on_confirmed)
	select_preset(&"vga_13h")


## Shows a preset's size, or keeps the size and shows Custom for an unknown id.
func select_preset(preset_id: StringName) -> void:
	for at: int in _presets.size():
		if _presets[at].id == preset_id:
			_choice.select(_choice.get_item_index(at))
			_show_size(_presets[at].size)
			_suggest_palette(_presets[at])
			return
	_choice.select(_choice.get_item_index(CUSTOM))


func set_custom_size(size: Vector2i) -> void:
	_width.value = size.x
	_height.value = size.y
	_on_size_edited(0.0)


func get_size_choice() -> Vector2i:
	return Vector2i(roundi(_width.value), roundi(_height.value))


## The chosen preset, or null for Custom or a size that no longer matches it.
func get_preset() -> CanvasPreset:
	var id: int = _choice.get_selected_id()
	if id == CUSTOM or _presets[id].size != get_size_choice():
		return null
	return _presets[id]


## Selects a built-in palette by id, or the default greys for an empty or unknown id.
func select_palette(palette_id: StringName) -> void:
	var id: int = DEFAULT_PALETTE
	for at: int in _builtins.size():
		if _builtins[at].id == palette_id:
			id = at
	_palette_choice.select(_palette_choice.get_item_index(id))


## The chosen built-in palette's id, or an empty id for the default greys.
func get_palette_id() -> StringName:
	var id: int = _palette_choice.get_selected_id()
	return &"" if id == DEFAULT_PALETTE else _builtins[id].id


func _on_choice_selected(index: int) -> void:
	var id: int = _choice.get_item_id(index)
	if id != CUSTOM:
		_show_size(_presets[id].size)
		_suggest_palette(_presets[id])


## Presets for a known machine pick its palette; the others leave the choice alone.
func _suggest_palette(preset: CanvasPreset) -> void:
	var suggested: StringName = BuiltinPalettes.for_preset(preset.id)
	if not suggested.is_empty():
		select_palette(suggested)


## A size typed by hand that no longer matches the preset makes it Custom.
func _on_size_edited(_value: float) -> void:
	if not _updating and get_preset() == null:
		_choice.select(_choice.get_item_index(CUSTOM))


func _show_size(size: Vector2i) -> void:
	_updating = true
	_width.value = size.x
	_height.value = size.y
	_updating = false


func _on_confirmed() -> void:
	var id: StringName = get_palette_id()
	create_requested.emit(get_size_choice(), get_preset(), null if id.is_empty() else BuiltinPalettes.make(id))


static func _palette_size(entry: BuiltinPalettes.Entry) -> int:
	var palette: Palette = BuiltinPalettes.make(entry.id)
	return 0 if palette == null else palette.size()


static func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	return label
