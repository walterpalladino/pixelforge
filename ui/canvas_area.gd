class_name CanvasArea
extends Control
## The central area of the editor: shows a CanvasView and lets the user move around.
##
## - Mouse wheel: zoom in and out around the cursor (integer 1× to 32×).
## - Middle mouse drag, or Space + left drag: pan.
## - Trackpad: two-finger scroll pans (at `pan_speed`), pinch zooms.
##
## Left and right button strokes that are not pans go to the tools, as
## pointer_pressed, pointer_dragged and pointer_released, in document pixels.
## The brush outline follows the pointer; the symmetry axes are moved by their
## handles outside the document edge.

signal zoom_changed(zoom: int)
## The document pixel under the mouse, and whether it lies inside the document.
signal cursor_moved(pixel: Vector2i, inside: bool)
## A left or right button stroke for the tools. Pixels may lie outside the document.
signal pointer_pressed(pixel: Vector2i, button: MouseButton)
signal pointer_dragged(pixel: Vector2i)
signal pointer_released(pixel: Vector2i, button: MouseButton)
## The Shift or Alt key went down or up.
signal modifiers_changed(shift: bool, alt: bool)
## A symmetry handle was dragged; the axis in document pixels.
signal symmetry_axis_dragged(axis: Vector2)

## Around the canvas when no theme says otherwise (the theme's CanvasArea/surround).
const BACKGROUND: Color = Color(0.13, 0.13, 0.14)
## Pinch factor that counts as one zoom step.
const MAGNIFY_STEP: float = 0.25
## Screen pixels per unit of trackpad scroll, at the standard speed.
const PAN_GESTURE_SPEED: float = 8.0
## The key held to pan with the left button. Rebindable once shortcuts exist (M6-05).
const PAN_KEY: Key = KEY_SPACE

## Two-finger scrolling speed, 1 being PAN_GESTURE_SPEED (AppSettings.pan_speed).
var pan_speed: float = 1.0

var layout: CanvasLayout:
	get:
		return _layout
var canvas: CanvasView:
	get:
		return _canvas
var grid: GridOverlay:
	get:
		return _grid
var brush_cursor: BrushCursor:
	get:
		return _brush_cursor
var symmetry_overlay: SymmetryOverlay:
	get:
		return _symmetry_overlay
var gradient_guide: GradientGuide:
	get:
		return _gradient_guide
var selection_overlay: SelectionOverlay:
	get:
		return _selection_overlay
var clash_overlay: ClashOverlay:
	get:
		return _clash_overlay
var attribute_layer: AttributeLayer:
	get:
		return _attribute_layer
## The second half of FLASH (M7-07), over the pixels.
var flash_layer: AttributeLayer:
	get:
		return _flash_layer
var text_overlay: TextOverlay:
	get:
		return _text_overlay
## Whether the 3×3 tile preview is shown.
var tile_mode: bool:
	get:
		return _tile_mode
## Whether a pan drag is under way.
var panning: bool:
	get:
		return _panning

var _layout: CanvasLayout = CanvasLayout.new()
var _canvas: CanvasView = CanvasView.new()
var _grid: GridOverlay = GridOverlay.new()
var _brush_cursor: BrushCursor = BrushCursor.new()
var _symmetry_overlay: SymmetryOverlay = SymmetryOverlay.new()
var _gradient_guide: GradientGuide = GradientGuide.new()
var _selection_overlay: SelectionOverlay = SelectionOverlay.new()
var _text_overlay: TextOverlay = TextOverlay.new()
var _clash_overlay: ClashOverlay = ClashOverlay.new()
var _attribute_layer: AttributeLayer = AttributeLayer.new()
var _flash_layer: AttributeLayer = AttributeLayer.new()
## The symmetry handle being dragged.
var _axis_drag: SymmetryOverlay.Handle = SymmetryOverlay.Handle.NONE
var _shift: bool = false
var _alt: bool = false
var _tile_mode: bool = false
var _document: Document = null
var _panning: bool = false
var _pan_key_down: bool = false
## Fit the document once the area has a size.
var _fit_pending: bool = false
var _magnify: float = 0.0
## The button of the tool stroke under way, or MOUSE_BUTTON_NONE.
var _stroke_button: MouseButton = MOUSE_BUTTON_NONE


func _init() -> void:
	name = "CanvasArea"
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_canvas)
	_flash_layer.name = "FlashLayer"
	add_child(_flash_layer)
	add_child(_attribute_layer)
	add_child(_grid)
	add_child(_clash_overlay)
	add_child(_symmetry_overlay)
	add_child(_selection_overlay)
	add_child(_text_overlay)
	add_child(_gradient_guide)
	add_child(_brush_cursor)
	resized.connect(_on_resized)
	_update_cursor()


## Shows a document, zoomed to fit and centred.
func set_document(shown: Document) -> void:
	if _document != null:
		_document.properties_changed.disconnect(_on_document_properties_changed)
		_document.size_changed.disconnect(_on_document_size_changed)
	_document = shown
	_canvas.set_document(shown)
	# Each document starts with true pixel shapes; square-pixel documents look the same.
	_layout.aspect_correction = true
	if _document != null:
		_document.properties_changed.connect(_on_document_properties_changed)
		_document.size_changed.connect(_on_document_size_changed)
		_layout.document_size = _document.size
		_layout.pixel_aspect = _document.pixel_aspect
		_set_overlay_size(_document.size)
	fit()


## Zooms so the whole document fits, and centres it.
func fit() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		_fit_pending = true
		return
	_fit_pending = false
	_layout.fit_in(size)
	_apply_layout(true)


## Shows true pixel shapes (on) or square pixels (off).
func set_aspect_correction(on: bool) -> void:
	var middle: Vector2 = _layout.to_document(size / 2.0)
	_layout.aspect_correction = on
	_layout.offset = size / 2.0 - middle * _layout.pixel_size()
	_apply_layout(false)


func is_aspect_correction() -> bool:
	return _layout.aspect_correction


## Shows the document 3×3 times, so seams show while drawing. Drawing coordinates
## still count from the middle copy.
func set_tile_mode(on: bool) -> void:
	_tile_mode = on
	_canvas.set_tiles(3 if on else 1)
	_grid.tile_border = on
	_apply_layout(false)


func set_zoom(new_zoom: int, anchor: Vector2) -> void:
	var before: int = _layout.zoom
	_layout.zoom_at(new_zoom, anchor)
	_apply_layout(_layout.zoom != before)


## Shows the active tool's brush under the pointer.
func set_brush_cursor(brush_size: int, shape: Brush.Shape) -> void:
	_brush_cursor.set_brush(brush_size, shape)


## Shows any brush outline under the pointer (see Brush.outline()).
func set_brush_outline(segments: PackedVector2Array) -> void:
	_brush_cursor.set_outline(segments)


func set_symmetry(mode: Symmetry.Mode, axis: Vector2) -> void:
	_symmetry_overlay.mode = mode
	_symmetry_overlay.axis = axis


## Shows a gradient guide (start and end in document coordinates), or hides it
## for empty points.
func set_gradient_guide(points: PackedVector2Array, radial: bool) -> void:
	_gradient_guide.radial = radial
	_gradient_guide.points = points


## Shows marching ants around `mask` placed at `at`, or none for null.
func set_selection_outline(mask: SelectionMask, at: Vector2i) -> void:
	_selection_overlay.show_mask(mask, at)


## The document pixel under a point in this control's coordinates.
func screen_to_pixel(screen_point: Vector2) -> Vector2i:
	return _layout.to_pixel(screen_point)


func _draw() -> void:
	var surround: Color = BACKGROUND
	if has_theme_color(&"surround", &"CanvasArea"):
		surround = get_theme_color(&"surround", &"CanvasArea")
	draw_rect(Rect2(Vector2.ZERO, size), surround)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventWithModifiers:
		_track_modifiers(event as InputEventWithModifiers)
	if event is InputEventMouseButton:
		_on_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventPanGesture:
		var gesture: InputEventPanGesture = event as InputEventPanGesture
		_layout.pan_by(-gesture.delta * PAN_GESTURE_SPEED * pan_speed)
		_apply_layout(false)
		accept_event()
	elif event is InputEventMagnifyGesture:
		_on_magnify(event as InputEventMagnifyGesture)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null:
		_track_modifiers(key)
	if key != null and key.keycode == PAN_KEY and not key.echo:
		_pan_key_down = key.pressed
		_update_cursor()
		if is_visible_in_tree():
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		# The key release would be missed while another window has focus.
		_pan_key_down = false
		_panning = false
		_axis_drag = SymmetryOverlay.Handle.NONE
		_set_modifiers(false, false)
		_update_cursor()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_brush_cursor.shown = false


func _on_mouse_button(button: InputEventMouseButton) -> void:
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				var steps: int = 1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				set_zoom(CanvasLayout.stepped_zoom(_layout.zoom, steps), button.position)
			accept_event()
		MOUSE_BUTTON_MIDDLE:
			_set_panning(button.pressed)
			accept_event()
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
			var on_overlay: Vector2 = button.position - _symmetry_overlay.position
			if button.button_index == MOUSE_BUTTON_LEFT and button.pressed and _pan_key_down \
					and _stroke_button == MOUSE_BUTTON_NONE:
				_set_panning(true)
			elif button.button_index == MOUSE_BUTTON_LEFT and not button.pressed and _panning:
				_set_panning(false)
			elif button.button_index == MOUSE_BUTTON_LEFT and button.pressed and _stroke_button == MOUSE_BUTTON_NONE \
					and _symmetry_overlay.handle_at(on_overlay) != SymmetryOverlay.Handle.NONE:
				_axis_drag = _symmetry_overlay.handle_at(on_overlay)
			elif button.button_index == MOUSE_BUTTON_LEFT and not button.pressed \
					and _axis_drag != SymmetryOverlay.Handle.NONE:
				_axis_drag = SymmetryOverlay.Handle.NONE
			elif button.pressed and _stroke_button == MOUSE_BUTTON_NONE and not _panning:
				_stroke_button = button.button_index
				pointer_pressed.emit(_layout.to_pixel(button.position), button.button_index)
			elif not button.pressed and button.button_index == _stroke_button:
				_stroke_button = MOUSE_BUTTON_NONE
				pointer_released.emit(_layout.to_pixel(button.position), button.button_index)
			accept_event()


func _on_mouse_motion(motion: InputEventMouseMotion) -> void:
	if _panning:
		_layout.pan_by(motion.relative)
		_apply_layout(false)
		accept_event()
	if _axis_drag != SymmetryOverlay.Handle.NONE:
		symmetry_axis_dragged.emit(
			_symmetry_overlay.dragged_axis(_axis_drag, motion.position - _symmetry_overlay.position))
		accept_event()
		return
	var pixel: Vector2i = _layout.to_pixel(motion.position)
	if _stroke_button != MOUSE_BUTTON_NONE:
		pointer_dragged.emit(pixel)
	_brush_cursor.pixel = pixel
	_brush_cursor.shown = not _panning and not _pan_key_down
	cursor_moved.emit(pixel, _layout.contains_pixel(pixel))


func _on_magnify(gesture: InputEventMagnifyGesture) -> void:
	_magnify += gesture.factor - 1.0
	if absf(_magnify) >= MAGNIFY_STEP:
		var steps: int = 1 if _magnify > 0.0 else -1
		_magnify = 0.0
		set_zoom(CanvasLayout.stepped_zoom(_layout.zoom, steps), gesture.position)
	accept_event()


func _set_panning(on: bool) -> void:
	_panning = on
	_update_cursor()


func _track_modifiers(event: InputEventWithModifiers) -> void:
	var shift_down: bool = event.shift_pressed
	var alt_down: bool = event.alt_pressed
	# A modifier key's own event reports the state before the press or release.
	var key: InputEventKey = event as InputEventKey
	if key != null and key.keycode == KEY_SHIFT:
		shift_down = key.pressed
	if key != null and key.keycode == KEY_ALT:
		alt_down = key.pressed
	_set_modifiers(shift_down, alt_down)


func _set_modifiers(shift_down: bool, alt_down: bool) -> void:
	if shift_down != _shift or alt_down != _alt:
		_shift = shift_down
		_alt = alt_down
		modifiers_changed.emit(shift_down, alt_down)


func _update_cursor() -> void:
	if _panning:
		mouse_default_cursor_shape = Control.CURSOR_DRAG
	elif _pan_key_down:
		mouse_default_cursor_shape = Control.CURSOR_MOVE
	else:
		mouse_default_cursor_shape = Control.CURSOR_CROSS
	if _panning or _pan_key_down:
		_brush_cursor.shown = false


## Places the canvas view where the layout says. `zoomed` reports the new zoom.
func _apply_layout(zoomed: bool) -> void:
	if size.x > 0.0 and size.y > 0.0:
		_layout.keep_visible(size)
	var rect: Rect2 = _layout.canvas_rect()
	if _tile_mode:
		_canvas.position = rect.position - rect.size
		_canvas.size = rect.size * 3.0
	else:
		_canvas.position = rect.position
		_canvas.size = rect.size
	for overlay: Control in [_flash_layer, _attribute_layer, _grid, _clash_overlay, _symmetry_overlay, _selection_overlay, _text_overlay, _gradient_guide,
			_brush_cursor]:
		overlay.position = rect.position
		overlay.size = rect.size
	if zoomed:
		zoom_changed.emit(_layout.zoom)


func _on_resized() -> void:
	if _fit_pending:
		fit()
	else:
		_apply_layout(false)


## Resized or rotated: same zoom, centred again.
func _on_document_size_changed(new_size: Vector2i) -> void:
	_layout.document_size = new_size
	_set_overlay_size(new_size)
	if size.x > 0.0 and size.y > 0.0:
		_layout.center_in(size)
	_apply_layout(false)


func _on_document_properties_changed() -> void:
	if _layout.pixel_aspect != _document.pixel_aspect:
		_layout.pixel_aspect = _document.pixel_aspect
		_apply_layout(false)


func _set_overlay_size(document_size: Vector2i) -> void:
	_grid.document_size = document_size
	_clash_overlay.document_size = document_size
	_symmetry_overlay.document_size = document_size
	_gradient_guide.document_size = document_size
	_selection_overlay.document_size = document_size
	_text_overlay.document_size = document_size
	_brush_cursor.document_size = document_size
