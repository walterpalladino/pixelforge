class_name AttributeLayer
extends Control
## Shows an attribute view over the canvas (M7-05): a picture of the document's
## size (RGBA8), drawn in place of the pixels, stretched like them. The editor's
## AttributeRenderer draws it; this only shows it.

var _texture: ImageTexture = null


func _init() -> void:
	name = "AttributeLayer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	resized.connect(queue_redraw)


## Shows `picture` (null hides the layer). Call again after the picture changes.
func show_picture(picture: Image) -> void:
	if picture == null:
		visible = false
		_texture = null
		return
	if _texture == null or Vector2i(_texture.get_size()) != picture.get_size():
		_texture = ImageTexture.create_from_image(picture)
	else:
		_texture.update(picture)
	visible = true
	queue_redraw()


func has_picture() -> bool:
	return _texture != null


func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false)
