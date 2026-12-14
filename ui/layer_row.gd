class_name LayerRow
extends PanelContainer
## One layer in the layers panel: visibility, lock, alpha lock and cycling
## switches, a thumbnail and the name; for Reference layers, an opacity slider.
## Icons replace the letter buttons with the UI theme (M6).
##
## The switches write the layer at once (they are not undo steps). Clicks, drags,
## renames and the visibility button go to the panel through signals.

## A mouse event on the row itself, for selecting and dragging.
signal row_input(row: LayerRow, event: InputEvent)
## The visibility button; `alt` asks for solo.
signal visibility_clicked(row: LayerRow, alt: bool)
signal rename_submitted(row: LayerRow, new_name: String)

const THUMBNAIL_BOX: Vector2i = Vector2i(36, 36)
const ACTIVE_COLOR: Color = Color(0.3, 0.45, 0.7, 0.55)
const DROP_COLOR: Color = Color(1.0, 0.8, 0.2, 0.9)

var layer: Layer:
	get:
		return _layer

var _layer: Layer
var _eye: Button = Button.new()
var _lock: Button = Button.new()
var _alpha_lock: Button = Button.new()
var _cycling: Button = Button.new()
var _thumbnail: TextureRect = TextureRect.new()
var _thumbnail_texture: ImageTexture = ImageTexture.new()
var _thumbnail_picture: Image = null
var _name: Label = Label.new()
var _name_edit: LineEdit = LineEdit.new()
var _opacity: HSlider = HSlider.new()
var _style: StyleBoxFlat = StyleBoxFlat.new()
var _alt_down: bool = false
var _drop_line: int = 0


func _init(shown: Layer) -> void:
	_layer = shown
	name = "LayerRow"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style.bg_color = Color.TRANSPARENT
	_style.set_content_margin_all(2.0)
	add_theme_stylebox_override("panel", _style)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(column)
	var line: HBoxContainer = HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(line)

	_add_switch(line, _eye, "Eye", "V", "Visible (Alt-click: show only this layer)")
	_eye.gui_input.connect(_on_eye_input)
	_eye.pressed.connect(func() -> void: visibility_clicked.emit(self, _alt_down))
	_add_switch(line, _lock, "Lock", "L", "Locked: no edits")
	_lock.toggled.connect(func(on: bool) -> void: _layer.locked = on)
	_add_switch(line, _alpha_lock, "AlphaLock", "A", "Alpha lock: paint only on opaque pixels")
	_alpha_lock.toggled.connect(func(on: bool) -> void: _layer.alpha_lock = on)
	_add_switch(line, _cycling, "Cycling", "C", "Colour cycling on this layer")
	_cycling.toggled.connect(func(on: bool) -> void: _layer.cycling_enabled = on)

	_thumbnail.name = "Thumbnail"
	_thumbnail.custom_minimum_size = Vector2(THUMBNAIL_BOX)
	_thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumbnail.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_thumbnail.mouse_filter = Control.MOUSE_FILTER_PASS
	_thumbnail.texture = _thumbnail_texture
	line.add_child(_thumbnail)
	_name.name = "Name"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.clip_text = true
	_name.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(_name)
	_name_edit.name = "NameEdit"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.visible = false
	_name_edit.text_submitted.connect(_on_name_submitted)
	_name_edit.gui_input.connect(_on_name_edit_input)
	_name_edit.focus_exited.connect(func() -> void:
		if _name_edit.visible:
			_on_name_submitted(_name_edit.text))
	line.add_child(_name_edit)

	_opacity.name = "Opacity"
	_opacity.min_value = 0.0
	_opacity.max_value = 1.0
	_opacity.step = 0.01
	_opacity.tooltip_text = "Opacity on screen only"
	_opacity.value_changed.connect(func(value: float) -> void: _layer.reference_opacity = value)
	column.add_child(_opacity)
	refresh()


## Shows the layer's current name and switches.
func refresh() -> void:
	_name.text = _layer.name
	_name.tooltip_text = _layer.name
	_eye.set_pressed_no_signal(_layer.visible)
	_lock.set_pressed_no_signal(_layer.locked)
	_alpha_lock.set_pressed_no_signal(_layer.alpha_lock)
	_cycling.set_pressed_no_signal(_layer.cycling_enabled)
	var reference: bool = _layer.kind == Layer.Kind.REFERENCE
	# Reference layers hold no indices: nothing to paint, lock or animate.
	_alpha_lock.disabled = reference
	_cycling.disabled = reference
	_opacity.visible = reference
	_opacity.set_value_no_signal(_layer.reference_opacity)


func set_thumbnail(picture: Image) -> void:
	_thumbnail_picture = picture
	_thumbnail_texture.set_image(picture)


## The picture last shown as thumbnail.
func get_thumbnail() -> Image:
	return _thumbnail_picture


func set_active(on: bool) -> void:
	_style.bg_color = ACTIVE_COLOR if on else Color.TRANSPARENT


## Marks where a dragged layer would land: -1 above this row, 1 below, 0 none.
func set_drop_line(side: int) -> void:
	_drop_line = side
	queue_redraw()


## Shows an editor for the name; Enter keeps it, Escape or an empty name drops it.
func begin_rename() -> void:
	_name.visible = false
	_name_edit.visible = true
	_name_edit.text = _layer.name
	if is_inside_tree():
		_name_edit.grab_focus()
		_name_edit.select_all()


func is_renaming() -> bool:
	return _name_edit.visible


func get_button(button_name: String) -> Button:
	return find_child(button_name, true, false) as Button


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		row_input.emit(self, event)


func _draw() -> void:
	if _drop_line != 0:
		var y: float = 0.0 if _drop_line < 0 else size.y
		draw_line(Vector2(0.0, y), Vector2(size.x, y), DROP_COLOR, 2.0)


func _add_switch(line: HBoxContainer, button: Button, button_name: String, letter: String, tip: String) -> void:
	button.name = button_name
	button.text = letter
	button.tooltip_text = tip
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(22.0, 0.0)
	line.add_child(button)


func _on_eye_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
		_alt_down = click.alt_pressed


func _on_name_edit_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_ESCAPE:
		_end_rename()
		_name_edit.accept_event()


func _on_name_submitted(text: String) -> void:
	_end_rename()
	if text.strip_edges() != _layer.name:
		rename_submitted.emit(self, text)


func _end_rename() -> void:
	_name_edit.visible = false
	_name.visible = true
