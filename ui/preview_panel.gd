class_name PreviewPanel
extends VBoxContainer
## The 1× preview (M6-02) in the right dock: the document as it will look, one
## document pixel to one screen pixel, always with true pixel shapes (aspect
## correction on, whatever the canvas shows), cycling with the same clock as the
## canvas. A document too big for the dock is shown at 1/2, 1/3… so each shown
## pixel still covers whole screen pixels; the heading then says so.

## Height the preview may take in the dock, in UI pixels.
const MAX_HEIGHT: float = 120.0

var _document: Document = null
var _view: CanvasView = CanvasView.new()
var _frame: Control = Control.new()
var _scale_text: Label = Label.new()
var _divisor: int = 1


func _init() -> void:
	name = "Preview"
	var heading: HBoxContainer = HBoxContainer.new()
	add_child(heading)
	var title: Label = Label.new()
	title.text = "Preview"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_scale_text.name = "Scale"
	heading.add_child(_scale_text)
	_frame.name = "Frame"
	_frame.clip_contents = true
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_frame.add_child(_view)
	add_child(_frame)
	resized.connect(_fit)


func set_document(shown: Document) -> void:
	if _document != null:
		_document.size_changed.disconnect(_on_size_changed)
		_document.properties_changed.disconnect(_fit)
	_document = shown
	_view.set_document(shown)
	if _document != null:
		_document.size_changed.connect(_on_size_changed)
		_document.properties_changed.connect(_fit)
	_fit()


func set_clock(clock: CycleClock) -> void:
	clock.time_changed.connect(_view.set_cycle_time)
	clock.enabled_changed.connect(_view.set_cycling_enabled)
	_view.set_cycle_time(clock.time)
	_view.set_cycling_enabled(clock.enabled)


func get_view() -> CanvasView:
	return _view


## 1 at 1×, 2 at 1/2 and so on.
func get_divisor() -> int:
	return _divisor


## The preview's size on screen, in screen pixels.
func shown_size() -> Vector2:
	return _view.size * _view.scale * _content_scale()


## Document pixels to screen pixels with true pixel shapes.
static func pixel_shape(pixel_aspect: float) -> Vector2:
	if pixel_aspect > 1.0:
		return Vector2(pixel_aspect, 1.0)
	if pixel_aspect < 1.0:
		return Vector2(1.0, 1.0 / pixel_aspect)
	return Vector2.ONE


## The smallest whole divisor that fits `wanted` screen pixels into `room`.
static func divisor_for(wanted: Vector2, room: Vector2) -> int:
	if room.x <= 0.0 or room.y <= 0.0:
		return 1
	return maxi(1, maxi(ceili(wanted.x / room.x - 0.0001), ceili(wanted.y / room.y - 0.0001)))


func _on_size_changed(_size: Vector2i) -> void:
	_fit()


func _fit() -> void:
	if _document == null:
		_frame.custom_minimum_size = Vector2.ZERO
		return
	var content: float = _content_scale()
	# Screen pixels wanted at 1×, and the room the dock gives (in screen pixels).
	var wanted: Vector2 = Vector2(_document.size) * pixel_shape(_document.pixel_aspect)
	var room: Vector2 = Vector2(size.x, MAX_HEIGHT) * content
	_divisor = divisor_for(wanted, room) if size.x > 0.0 else 1
	_view.size = Vector2(_document.size)
	_view.position = Vector2.ZERO
	_view.scale = pixel_shape(_document.pixel_aspect) / (content * _divisor)
	_frame.custom_minimum_size = (wanted / (content * _divisor)).floor()
	_scale_text.text = "1×" if _divisor == 1 else "1/%d×" % _divisor
	_scale_text.tooltip_text = "One picture pixel to one screen pixel, true pixel shape." if _divisor == 1 \
		else "Too big for the dock at 1×: shown at 1/%d." % _divisor


func _content_scale() -> float:
	return get_window().content_scale_factor if is_inside_tree() else 1.0
