class_name PaletteStrip
extends PanelContainer
## The bottom dock: the primary and secondary colours, and every palette entry as
## a swatch, in as many rows as the width needs. Left click on a swatch makes it
## the primary colour, right click the secondary; the swap button (or X)
## exchanges them. Hovering a swatch shows its index and colour.
## (M3 adds the cycle range brackets over the swatches.)

## Built of the two parts below; tests reach them through these.
var swatches: Swatches:
	get:
		return _swatches
var pair: ColorPair:
	get:
		return _pair

var _session: EditorSession = null
var _document: Document = null
var _swatches: Swatches = Swatches.new()
var _pair: ColorPair = ColorPair.new()
var _swap: Button = Button.new()


func _init() -> void:
	name = "PaletteStrip"
	var margins: MarginContainer = MarginContainer.new()
	for side: String in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margins.add_theme_constant_override(side, 4)
	add_child(margins)
	var row: HBoxContainer = HBoxContainer.new()
	margins.add_child(row)
	row.add_child(_pair)
	_swap.name = "Swap"
	_swap.icon = AppTheme.icon(&"swap")
	_swap.tooltip_text = "Swap primary and secondary (X)"
	_swap.focus_mode = Control.FOCUS_NONE
	_swap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_swap.pressed.connect(_on_swap_pressed)
	row.add_child(_swap)
	row.add_child(VSeparator.new())
	_swatches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_swatches.picked.connect(_on_picked)
	_swatches.bracket_dragged.connect(_on_bracket_dragged)
	_swatches.bracket_released.connect(func() -> void: _session.commit_range_edit())
	row.add_child(_swatches)


func set_session(session: EditorSession) -> void:
	_session = session
	session.document_changed.connect(_on_document_changed)
	session.active_layer_changed.connect(func(_layer: Layer) -> void: _sync_ranges())
	_on_document_changed()


## Moves one end of range `range_at` in the edited set onto entry `index` (the
## other end follows when they would cross). Live: the release makes the undo step.
func drag_bracket(range_at: int, side: int, index: int) -> void:
	var ranges: CycleRangeSet = _session.edited_ranges()
	if range_at < 0 or range_at >= ranges.count():
		return
	var cycle: CycleRange = ranges.get_range(range_at)
	if side == Swatches.START:
		_session.preview_range_bounds(range_at, index, maxi(index, cycle.end_index))
	else:
		_session.preview_range_bounds(range_at, mini(index, cycle.start_index), index)


func _on_bracket_dragged(range_at: int, side: int, index: int) -> void:
	drag_bracket(range_at, side, index)


## Sets the primary (left button) or secondary (right button) index.
func pick(index: int, button: MouseButton) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		_document.secondary_index = index
	else:
		_document.primary_index = index


func _on_picked(index: int, button: MouseButton) -> void:
	pick(index, button)


func _on_swap_pressed() -> void:
	_session.swap_colors()


func _on_document_changed() -> void:
	if _document != null:
		_document.palette_changed.disconnect(_sync)
		_document.properties_changed.disconnect(_sync)
		_document.ranges_changed.disconnect(_sync_ranges)
		_document.layer_ranges_changed.disconnect(_on_layer_changed)
		_document.layer_properties_changed.disconnect(_on_layer_changed)
	_document = _session.document
	_document.palette_changed.connect(_sync)
	_document.properties_changed.connect(_sync)
	_document.ranges_changed.connect(_sync_ranges)
	_document.layer_ranges_changed.connect(_on_layer_changed)
	_document.layer_properties_changed.connect(_on_layer_changed)
	_sync()
	_sync_ranges()


## Brackets show the set the range editor edits.
func _sync_ranges() -> void:
	_swatches.ranges = _session.edited_ranges().get_ranges()


func _on_layer_changed(_layer: Layer) -> void:
	_sync_ranges()


func _sync() -> void:
	var palette: Palette = _document.get_palette()
	_swatches.palette = palette
	_swatches.primary = _document.primary_index
	_swatches.secondary = _document.secondary_index
	_pair.primary_color = palette.get_color(_document.primary_index)
	_pair.secondary_color = palette.get_color(_document.secondary_index)
	_pair.tooltip_text = "Primary %d, secondary %d" % [_document.primary_index, _document.secondary_index]


## Every entry as a swatch, wrapping to the width. Swatches shrink (down to
## MIN_CELL) so the strip needs no more than MAX_ROWS rows.
class Swatches:
	extends Control

	## A swatch was clicked with the left or right button.
	signal picked(index: int, button: MouseButton)
	## A bracket end of range `range_at` (START or END) was dragged onto `index`.
	signal bracket_dragged(range_at: int, side: int, index: int)
	## The bracket drag ended.
	signal bracket_released

	const CELL: float = 16.0
	const MIN_CELL: float = 8.0
	const MAX_ROWS: int = 4
	const PRIMARY_MARK: Color = Color.WHITE
	const SECONDARY_MARK: Color = Color(1.0, 1.0, 1.0, 0.85)
	const START: int = 0
	const END: int = 1
	## The top part of an end swatch that grabs the bracket end instead of picking.
	const HANDLE_FRACTION: float = 0.45
	const NO_HANDLE: Vector2i = Vector2i(-1, -1)

	## The side of one swatch at the present width.
	var cell: float = CELL
	var palette: Palette = null:
		set(value):
			palette = value
			fit()
	var primary: int = 0:
		set(value):
			primary = value
			queue_redraw()
	var secondary: int = 0:
		set(value):
			secondary = value
			queue_redraw()
	## The cycle ranges drawn as brackets over the swatches (the edited set).
	var ranges: Array[CycleRange] = []:
		set(value):
			ranges = value
			queue_redraw()

	var _drag: Vector2i = NO_HANDLE

	func _init() -> void:
		name = "Swatches"
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(CELL, CELL)
		resized.connect(fit)

	## Swatches per row at the present width.
	func columns() -> int:
		return maxi(1, floori(size.x / cell))

	func cell_rect(index: int) -> Rect2:
		var per_row: int = columns()
		return Rect2(Vector2(index % per_row, floori(float(index) / per_row)) * cell, Vector2(cell, cell))

	## The entry under a point in this control, or -1.
	func index_at(point: Vector2) -> int:
		if palette == null or point.x < 0.0 or point.y < 0.0:
			return -1
		var column: int = floori(point.x / cell)
		if column >= columns():
			return -1
		var index: int = floori(point.y / cell) * columns() + column
		return index if index < palette.size() else -1

	## The bracket end under a point as (range, START or END), or NO_HANDLE: the
	## top part of a range's first or last swatch. Where one swatch is both, its
	## left half is the start and its right half the end.
	func handle_at(point: Vector2) -> Vector2i:
		var index: int = index_at(point)
		if index < 0:
			return NO_HANDLE
		var rect: Rect2 = cell_rect(index)
		if point.y - rect.position.y > cell * HANDLE_FRACTION:
			return NO_HANDLE
		var right_half: bool = point.x - rect.position.x >= cell / 2.0
		for at: int in ranges.size():
			var cycle: CycleRange = ranges[at]
			if index == cycle.end_index and (index != cycle.start_index or right_half):
				return Vector2i(at, END)
			if index == cycle.start_index:
				return Vector2i(at, START)
		return NO_HANDLE

	func is_dragging_bracket() -> bool:
		return _drag != NO_HANDLE

	func _gui_input(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if motion != null and _drag != NO_HANDLE:
			var over: int = index_at(motion.position.clamp(Vector2.ZERO, size - Vector2.ONE))
			if over >= 0:
				bracket_dragged.emit(_drag.x, _drag.y, over)
			accept_event()
			return
		if click == null:
			return
		if not click.pressed:
			if click.button_index == MOUSE_BUTTON_LEFT and _drag != NO_HANDLE:
				_drag = NO_HANDLE
				bracket_released.emit()
				accept_event()
			return
		if click.button_index != MOUSE_BUTTON_LEFT and click.button_index != MOUSE_BUTTON_RIGHT:
			return
		if click.button_index == MOUSE_BUTTON_LEFT:
			_drag = handle_at(click.position)
			if _drag != NO_HANDLE:
				accept_event()
				return
		var index: int = index_at(click.position)
		if index >= 0:
			picked.emit(index, click.button_index)
			accept_event()

	func _get_tooltip(at_position: Vector2) -> String:
		var index: int = index_at(at_position)
		if index < 0:
			return ""
		return "%d  #%s" % [index, palette.get_color(index).to_html(false)]

	func _draw() -> void:
		if palette == null:
			return
		# Swatches sit in the theme's dark surround, Deluxe Paint style.
		var gap: Color = Color.BLACK
		if has_theme_color(&"surround", &"CanvasArea"):
			gap = get_theme_color(&"surround", &"CanvasArea")
		for index: int in palette.size():
			var rect: Rect2 = cell_rect(index)
			draw_rect(rect, gap)
			draw_rect(rect.grow(-1.0), palette.get_color(index))
		# Secondary: a dashed frame; primary: a solid frame on top.
		var second: Rect2 = cell_rect(secondary).grow(-1.0)
		var corners: PackedVector2Array = [second.position, Vector2(second.end.x, second.position.y),
			second.end, Vector2(second.position.x, second.end.y), second.position]
		for at: int in 4:
			draw_dashed_line(corners[at], corners[at + 1], Color.BLACK, 3.0, 2.0)
			draw_dashed_line(corners[at], corners[at + 1], SECONDARY_MARK, 1.0, 2.0)
		var first: Rect2 = cell_rect(primary)
		draw_rect(first.grow(-1.5), Color.BLACK, false, 3.0)
		draw_rect(first.grow(-1.5), PRIMARY_MARK, false, 1.0)
		for cycle: CycleRange in ranges:
			_draw_bracket(cycle)

	## A bar along the top of the range's swatches with a tick down at each end:
	## black with a white core, readable over any colour; dimmed when inactive.
	func _draw_bracket(cycle: CycleRange) -> void:
		var last: int = mini(cycle.end_index, palette.size() - 1)
		if cycle.start_index > last:
			return
		var core: Color = Color.WHITE if cycle.active else Color(0.6, 0.6, 0.6)
		var tick: float = floorf(cell * HANDLE_FRACTION)
		for index: int in range(cycle.start_index, last + 1):
			var rect: Rect2 = cell_rect(index)
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), Color.BLACK)
			draw_rect(Rect2(rect.position + Vector2(0.0, 1.0), Vector2(rect.size.x, 1.0)), core)
		var start: Rect2 = cell_rect(cycle.start_index)
		draw_rect(Rect2(start.position, Vector2(3.0, tick)), Color.BLACK)
		draw_rect(Rect2(start.position + Vector2(1.0, 1.0), Vector2(1.0, tick - 2.0)), core)
		if last == cycle.end_index:
			var end: Rect2 = cell_rect(last)
			var x: float = end.end.x - 3.0
			draw_rect(Rect2(Vector2(x, end.position.y), Vector2(3.0, tick)), Color.BLACK)
			draw_rect(Rect2(Vector2(x + 1.0, end.position.y + 1.0), Vector2(1.0, tick - 2.0)), core)

	## Picks the swatch size and asks for the height the rows need at the
	## present width. Runs on every resize; before the first layout (no width
	## yet) it keeps one full-size row.
	func fit() -> void:
		var count: int = palette.size() if palette != null else 1
		var rows: int = 1
		cell = CELL
		if size.x >= CELL:
			var rows_wanted: int = ceili(float(count) / maxi(1, floori(size.x / CELL)))
			if rows_wanted > MAX_ROWS:
				var per_row: int = ceili(float(count) / MAX_ROWS)
				cell = clampf(floorf(size.x / per_row), MIN_CELL, CELL)
			rows = ceili(float(count) / columns())
		if not is_equal_approx(custom_minimum_size.y, rows * cell):
			custom_minimum_size = Vector2(MIN_CELL, rows * cell)
		queue_redraw()


## The primary colour in front, the secondary behind it.
class ColorPair:
	extends Control

	const SIDE: float = 26.0
	const OFFSET: float = 12.0

	var primary_color: Color = Color.WHITE:
		set(value):
			primary_color = value
			queue_redraw()
	var secondary_color: Color = Color.BLACK:
		set(value):
			secondary_color = value
			queue_redraw()

	func _init() -> void:
		name = "ColorPair"
		custom_minimum_size = Vector2(SIDE + OFFSET, SIDE + OFFSET)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		var back: Rect2 = Rect2(Vector2(OFFSET, OFFSET), Vector2(SIDE, SIDE))
		var front: Rect2 = Rect2(Vector2.ZERO, Vector2(SIDE, SIDE))
		for swatch: Rect2 in [back, front]:
			draw_rect(swatch, secondary_color if swatch == back else primary_color)
			draw_rect(swatch, Color.BLACK, false, 1.0)
			draw_rect(swatch.grow(-1.0), Color(1.0, 1.0, 1.0, 0.6), false, 1.0)
