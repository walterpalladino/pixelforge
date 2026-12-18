class_name NewDocumentDialog
extends ConfirmationDialog
## Asks for the size and palette of a new document: a preset or a custom width
## and height, and the default greys or a built-in palette. Choosing a preset
## suggests the palette that suits it (for example C64 Pepto for the C64 sizes).
## When PixelForge knows retro targets (M7-01), a Target choice comes first: a
## target sets the size and palette itself.

## `preset` is null for a custom size, `palette` null for the default greys.
signal create_requested(size: Vector2i, preset: CanvasPreset, palette: Palette)
## A document for a retro target instead.
signal target_requested(profile_id: StringName, mode_id: StringName, screen_id: StringName)

## Item id of the Custom entry; presets use their position in the list.
## (OptionButton treats -1 as "no id", so it cannot be used here.)
const CUSTOM: int = 1000
const DEFAULT_PALETTE: int = 1000
## Item id of the no-target entry; targets use their position in `_targets`.
const NO_TARGET: int = 1000


## One target the Target choice offers: a profile's mode on one of its screens.
class TargetEntry:
	extends RefCounted
	var profile: TargetProfile
	var mode: TargetMode
	var screen: TargetScreen

var _presets: Array[CanvasPreset] = CanvasPreset.all()
var _choice: OptionButton = OptionButton.new()
var _width: SpinBox = SpinBox.new()
var _height: SpinBox = SpinBox.new()
var _builtins: Array[BuiltinPalettes.Entry] = BuiltinPalettes.all()
## Item ids are positions in `_builtins`, or DEFAULT_PALETTE.
var _palette_choice: OptionButton = OptionButton.new()
## Set while the dialog itself changes the spin boxes.
var _updating: bool = false
var _targets: Array[TargetEntry] = []
var _target_choice: OptionButton = OptionButton.new()
var _target_label: Label = _label("Target")


func _init() -> void:
	title = "New Document"
	ok_button_text = "Create"
	var form: GridContainer = GridContainer.new()
	form.columns = 2
	form.add_child(_target_label)
	form.add_child(_target_choice)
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
	_target_choice.name = "Target"
	_target_choice.item_selected.connect(func(_index: int) -> void: _show_target())
	confirmed.connect(_on_confirmed)
	about_to_popup.connect(refresh_targets)
	select_preset(&"vga_13h")
	refresh_targets()


## Lists the targets PixelForge knows now; the Target row shows only when there
## are some. Keeps the chosen target when it is still there.
func refresh_targets() -> void:
	var chosen: TargetEntry = get_target()
	_targets.clear()
	_target_choice.clear()
	_target_choice.add_item("None", NO_TARGET)
	# A heading per platform (an OptionButton has no submenus), its profiles under it.
	for platform: String in TargetProfiles.platforms():
		_target_choice.add_separator(platform)
		for profile: TargetProfile in TargetProfiles.of_platform(platform):
			for mode: TargetMode in profile.modes:
				for screen: TargetScreen in mode.screens:
					var entry: TargetEntry = TargetEntry.new()
					entry.profile = profile
					entry.mode = mode
					entry.screen = screen
					# The machine too: the closed button shows only the item.
					_target_choice.add_item("%s — %d×%d" % [profile.describe(mode, screen), screen.size.x, screen.size.y],
						_targets.size())
					_targets.append(entry)
	var visible_row: bool = not _targets.is_empty()
	_target_label.visible = visible_row
	_target_choice.visible = visible_row
	if chosen != null:
		select_target(chosen.profile.id, chosen.mode.id, chosen.screen.id)
	else:
		_target_choice.select(_target_choice.get_item_index(NO_TARGET))
		_show_target()


## Chooses a target, or none for ids PixelForge does not know.
func select_target(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> void:
	var id: int = NO_TARGET
	for at: int in _targets.size():
		var entry: TargetEntry = _targets[at]
		if entry.profile.id == profile_id and entry.mode.id == mode_id and entry.screen.id == screen_id:
			id = at
	_target_choice.select(_target_choice.get_item_index(id))
	_show_target()


## The chosen target, or null for none.
func get_target() -> TargetEntry:
	var id: int = _target_choice.get_selected_id()
	return null if id == NO_TARGET or id < 0 or id >= _targets.size() else _targets[id]


## A target sets the size and palette, so their controls show it and wait.
func _show_target() -> void:
	var entry: TargetEntry = get_target()
	for control: Control in [_choice, _width, _height, _palette_choice] as Array[Control]:
		_set_enabled(control, entry == null)
	if entry != null:
		_show_size(entry.screen.size)
		_choice.select(_choice.get_item_index(CUSTOM))


static func _set_enabled(control: Control, enabled: bool) -> void:
	var button: BaseButton = control as BaseButton
	if button != null:
		button.disabled = not enabled
	var spin: SpinBox = control as SpinBox
	if spin != null:
		spin.editable = enabled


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
	var entry: TargetEntry = get_target()
	if entry != null:
		target_requested.emit(entry.profile.id, entry.mode.id, entry.screen.id)
		return
	var id: StringName = get_palette_id()
	create_requested.emit(get_size_choice(), get_preset(), null if id.is_empty() else BuiltinPalettes.make(id))


static func _palette_size(entry: BuiltinPalettes.Entry) -> int:
	var palette: Palette = BuiltinPalettes.make(entry.id)
	return 0 if palette == null else palette.size()


static func _label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	return label
