class_name TextOverlay
extends Control
## The text being typed: its pixels in the palette's colours (for new text; an
## edited Text layer shows on the layer itself), the box it takes, and a blinking
## caret. Hidden when nothing is typed.
##
## Like the GridOverlay it covers exactly the document's rectangle on screen.

const BLINK_TIME: float = 0.5
const BOX_DARK: Color = Color(0.0, 0.0, 0.0, 0.8)
const BOX_LIGHT: Color = Color(1.0, 1.0, 1.0, 0.9)

var document_size: Vector2i = Vector2i(320, 200):
	set(value):
		document_size = value.max(Vector2i.ONE)
		queue_redraw()
## Whether the caret shows now (it blinks).
var caret_shown: bool:
	get:
		return _caret_shown

var _preview: ImageTexture = null
var _preview_at: Vector2i = Vector2i.ZERO
var _box: Rect2i = Rect2i()
var _caret: Rect2i = Rect2i()
var _caret_shown: bool = true
var _clock: float = 0.0


func _init() -> void:
	name = "TextOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	set_process(false)
	resized.connect(queue_redraw)


## Shows text being typed: `picture` (RG8, or null for none) at `at` in the
## palette's colours, its box and the caret, all in document pixels.
func show_text(picture: Image, at: Vector2i, colors: PackedColorArray, box: Rect2i, caret: Rect2i) -> void:
	_preview = ImageTexture.create_from_image(colored(picture, colors)) if picture != null else null
	_preview_at = at
	_box = box
	_caret = caret
	_caret_shown = true
	_clock = 0.0
	visible = true
	set_process(true)
	queue_redraw()


func hide_text() -> void:
	_preview = null
	visible = false
	set_process(false)


## RGBA8 of an RG8 picture: each opaque pixel in its palette colour.
static func colored(picture: Image, colors: PackedColorArray) -> Image:
	var size: Vector2i = picture.get_size()
	var source: PackedByteArray = picture.get_data()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size.x * size.y * 4)
	for at: int in size.x * size.y:
		if source[at * 2 + 1] == IndexImage.TRANSPARENT:
			continue
		var index: int = source[at * 2]
		var color: Color = colors[index] if index < colors.size() else Color.BLACK
		bytes[at * 4] = color.r8
		bytes[at * 4 + 1] = color.g8
		bytes[at * 4 + 2] = color.b8
		bytes[at * 4 + 3] = 255
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, bytes)


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= BLINK_TIME:
		_clock = fmod(_clock, BLINK_TIME)
		_caret_shown = not _caret_shown
		queue_redraw()


func _draw() -> void:
	var per_pixel: Vector2 = size / Vector2(document_size)
	if _preview != null:
		draw_texture_rect(_preview, Rect2(Vector2(_preview_at) * per_pixel, Vector2(_preview.get_size()) * per_pixel),
			false)
	var box: Rect2 = Rect2(Vector2(_box.position) * per_pixel, Vector2(_box.size) * per_pixel)
	draw_rect(box.grow(1.0), BOX_DARK, false, 1.0)
	draw_rect(box, BOX_LIGHT, false, 1.0)
	if _caret_shown:
		var caret: Rect2 = Rect2(Vector2(_caret.position) * per_pixel,
			Vector2(maxf(1.0, per_pixel.x * 0.25), _caret.size.y * per_pixel.y))
		draw_rect(caret.grow(1.0), BOX_DARK)
		draw_rect(caret, BOX_LIGHT)
