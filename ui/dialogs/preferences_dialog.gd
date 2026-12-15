class_name PreferencesDialog
extends ConfirmationDialog
## Edit > Preferences: the groups listed on the left, the chosen group's settings
## on the right, under headings. Changes go into AppSettings and show at once
## (`previewed`); OK saves them, Cancel puts back what was set before.

## A setting moved; AppSettings holds it, not saved yet.
signal previewed

## The groups, in the order listed.
const PAGES: Array[String] = ["Canvas", "Input"]
## Cell sizes offered by name; any other size is Custom.
const CELL_SIZES: Array[Vector2i] = [Vector2i(8, 8), Vector2i(4, 8), Vector2i(16, 16)]
const NAV_WIDTH: float = 110.0
const PAGE_SIZE: Vector2 = Vector2(400.0, 210.0)
const LABEL_WIDTH: float = 120.0
const SWATCH_SIZE: Vector2 = Vector2(48.0, 18.0)
## Inside the page frame, and above each heading but the first.
const PAGE_MARGIN: int = 6
const HEADING_GAP: float = 8.0

var _nav: ItemList = ItemList.new()
var _pages: Array[Control] = []
var _earlier: AppSettings.Values = null
var _pixel_color: ColorPickerButton = ColorPickerButton.new()
var _cell_choice: OptionButton = OptionButton.new()
var _cell_width: SpinBox = SpinBox.new()
var _cell_height: SpinBox = SpinBox.new()
var _cell_color: ColorPickerButton = ColorPickerButton.new()
var _cell_hidden: Label = Label.new()
var _pan_speed: HSlider = HSlider.new()
var _pan_speed_text: Label = Label.new()


func _init() -> void:
	title = "Preferences"
	var sides: HBoxContainer = HBoxContainer.new()
	sides.add_theme_constant_override("separation", 8)
	add_child(sides)
	_nav.name = "Groups"
	_nav.custom_minimum_size = Vector2(NAV_WIDTH, PAGE_SIZE.y)
	for page: String in PAGES:
		_nav.add_item(page)
	_nav.item_selected.connect(show_page)
	sides.add_child(_nav)
	var stack: PanelContainer = PanelContainer.new()
	stack.custom_minimum_size = PAGE_SIZE
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sides.add_child(stack)
	for page: Control in [_canvas_page(), _input_page()]:
		var margin: MarginContainer = MarginContainer.new()
		for side: String in ["left", "top", "right", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, PAGE_MARGIN)
		margin.add_child(page)
		stack.add_child(margin)
		_pages.append(margin)
	show_page(0)
	confirmed.connect(_keep)
	canceled.connect(_restore)


## Fills the dialog from AppSettings; call before showing it. `cell_grid_shown`
## says whether View > Cell Grid is on (a note says so when it is not).
func prepare(cell_grid_shown: bool = true) -> void:
	_earlier = AppSettings.values()
	_pixel_color.color = AppSettings.pixel_grid_color
	_cell_color.color = AppSettings.cell_color
	_show_cell_size(AppSettings.cell_size)
	_cell_hidden.visible = not cell_grid_shown
	_pan_speed.set_value_no_signal(AppSettings.pan_speed * 100.0)
	_show_speed()
	reset_size()


## Shows the group at `at` in PAGES.
func show_page(at: int) -> void:
	for page: int in _pages.size():
		_pages[page].visible = page == at
	_nav.select(at)


func get_page() -> String:
	for page: int in _pages.size():
		if _pages[page].visible:
			return PAGES[page]
	return ""


func get_pan_speed() -> float:
	return _pan_speed.value / 100.0


func set_pan_speed(speed: float) -> void:
	_pan_speed.value = speed * 100.0


func get_cell_size() -> Vector2i:
	return Vector2i(roundi(_cell_width.value), roundi(_cell_height.value))


func set_cell_size(cell: Vector2i) -> void:
	_show_cell_size(cell)
	_change()


func set_cell_color(color: Color) -> void:
	_cell_color.color = color
	_change()


func set_pixel_grid_color(color: Color) -> void:
	_pixel_color.color = color
	_change()


# Pages ----------------------------------------------------------------------------

func _canvas_page() -> Control:
	var page: VBoxContainer = _page("Canvas")
	_heading(page, "Pixel grid")
	_pixel_color.name = "PixelGridColor"
	_row(page, "Colour", _pixel_color, false)
	_heading(page, "Cell grid")
	_cell_choice.name = "CellSize"
	for cell: Vector2i in CELL_SIZES:
		_cell_choice.add_item("%d×%d" % [cell.x, cell.y])
	_cell_choice.add_item("Custom")
	_cell_choice.item_selected.connect(func(at: int) -> void:
		if at < CELL_SIZES.size():
			set_cell_size(CELL_SIZES[at]))
	_row(page, "Size", _cell_choice)
	var sides: HBoxContainer = HBoxContainer.new()
	for side: SpinBox in [_cell_width, _cell_height]:
		side.min_value = 1
		side.max_value = GridOverlay.MAX_CELL_SIDE
		side.rounded = true
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.value_changed.connect(func(_value: float) -> void:
			_select_cell_choice()
			_change())
	_cell_width.name = "CellWidth"
	_cell_height.name = "CellHeight"
	sides.add_child(_cell_width)
	var by: Label = Label.new()
	by.text = "×"
	sides.add_child(by)
	sides.add_child(_cell_height)
	_row(page, "Width × height", sides)
	_cell_color.name = "CellColor"
	_row(page, "Colour", _cell_color, false)
	_cell_hidden.name = "CellHidden"
	_cell_hidden.text = "The cell grid is hidden: View > Cell Grid shows it."
	_cell_hidden.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cell_hidden.custom_minimum_size = Vector2(PAGE_SIZE.x - 2.0 * PAGE_MARGIN - 8.0, 0.0)
	page.add_child(_cell_hidden)
	for picker: ColorPickerButton in [_pixel_color, _cell_color]:
		picker.edit_alpha = true
		picker.custom_minimum_size = SWATCH_SIZE
		picker.color_changed.connect(func(_color: Color) -> void: _change())
	return page


func _input_page() -> Control:
	var page: VBoxContainer = _page("Input")
	_heading(page, "Trackpad and Magic Mouse")
	_pan_speed.name = "PanSpeed"
	_pan_speed.min_value = AppSettings.PAN_SPEED_MIN * 100.0
	_pan_speed.max_value = AppSettings.PAN_SPEED_MAX * 100.0
	_pan_speed.step = 5.0
	_pan_speed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pan_speed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pan_speed.value_changed.connect(func(_value: float) -> void:
		_show_speed()
		_change())
	var speed: HBoxContainer = HBoxContainer.new()
	speed.add_child(_pan_speed)
	_pan_speed_text.name = "PanSpeedText"
	_pan_speed_text.custom_minimum_size = Vector2(56.0, 0.0)
	_pan_speed_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed.add_child(_pan_speed_text)
	_row(page, "Scroll speed", speed)
	var note: Label = Label.new()
	note.text = "How far two-finger scrolling moves the canvas; 100 % is the standard speed. " \
		+ "Dragging to pan always follows the pointer."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(PAGE_SIZE.x - 2.0 * PAGE_MARGIN - 8.0, 0.0)
	page.add_child(note)
	return page


func _page(page_name: String) -> VBoxContainer:
	var page: VBoxContainer = VBoxContainer.new()
	page.name = page_name
	page.add_theme_constant_override("separation", 6)
	return page


func _heading(page: VBoxContainer, text: String) -> void:
	if page.get_child_count() > 0:
		var gap: Control = Control.new()
		gap.custom_minimum_size = Vector2(0.0, HEADING_GAP)
		page.add_child(gap)
	var heading: Label = Label.new()
	heading.text = text
	heading.theme_type_variation = &"HeaderSmall"
	page.add_child(heading)
	page.add_child(HSeparator.new())


## A labelled setting; `fill` stretches the control across the page.
func _row(page: VBoxContainer, text: String, control: Control, fill: bool = true) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL if fill else Control.SIZE_SHRINK_BEGIN
	row.add_child(control)
	page.add_child(row)


# Changes --------------------------------------------------------------------------

func _show_cell_size(cell: Vector2i) -> void:
	_cell_width.set_value_no_signal(cell.x)
	_cell_height.set_value_no_signal(cell.y)
	_select_cell_choice()


func _select_cell_choice() -> void:
	var known: int = CELL_SIZES.find(get_cell_size())
	_cell_choice.select(known if known >= 0 else CELL_SIZES.size())


func _show_speed() -> void:
	_pan_speed_text.text = "%d %%" % roundi(_pan_speed.value)


func _change() -> void:
	AppSettings.pan_speed = get_pan_speed()
	AppSettings.pixel_grid_color = _pixel_color.color
	AppSettings.cell_size = get_cell_size()
	AppSettings.cell_color = _cell_color.color
	previewed.emit()


func _keep() -> void:
	_change()
	AppSettings.save_file()
	_earlier = null


func _restore() -> void:
	if _earlier != null:
		AppSettings.restore(_earlier)
		_earlier = null
	previewed.emit()
