class_name PaletteTexture
extends RefCounted
## A palette on the GPU: a 256×1 RGBA8 texture shared by every layer's material.
## Entries past the end of the palette are black, so stray indices show as black
## rather than as garbage. Rebuilding costs one 1 KB upload.

const WIDTH: int = 256

var texture: ImageTexture:
	get:
		return _texture

## The picture last uploaded (reading the GPU texture back needs a real screen).
var image: Image:
	get:
		return _image

var _texture: ImageTexture = ImageTexture.new()
var _image: Image


func _init(palette: Palette = null) -> void:
	_image = build_image(palette)
	_texture.set_image(_image)


## Uploads the palette's colours. Call after every palette edit.
func update(palette: Palette) -> void:
	_image = build_image(palette)
	_texture.update(_image)


## The 256×1 image the texture holds for a palette (null gives all black).
static func build_image(palette: Palette) -> Image:
	var colors: PackedByteArray = PackedByteArray()
	colors.resize(WIDTH * 4)
	for index: int in WIDTH:
		var color: Color = Color.BLACK
		if palette != null and index < palette.size():
			color = palette.get_color(index)
		colors[index * 4] = color.r8
		colors[index * 4 + 1] = color.g8
		colors[index * 4 + 2] = color.b8
		colors[index * 4 + 3] = 255
	return Image.create_from_data(WIDTH, 1, false, Image.FORMAT_RGBA8, colors)
