class_name Thumbnail
extends RefCounted
## Small pictures of a document (to recognise its file by) and of single layers
## (for the layers panel). It samples one document
## pixel per thumbnail pixel (nearest), so it stays quick for 32 layers at
## 1024×1024. Pixel aspect is kept; cycling is not applied (the colours at time 0).

## The thumbnail fits in this box.
const MAX_SIZE: Vector2i = Vector2i(256, 256)


static func of(document: Document) -> Image:
	var shown: Array[Layer] = []
	for layer: Layer in document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			shown.append(layer)
	return of_layers(document, shown, MAX_SIZE)


## A thumbnail of one layer that fits in `box`, as for the layers panel. Reference
## layers show their truecolour picture; transparent pixels stay transparent.
static func of_layer(document: Document, layer: Layer, box: Vector2i) -> Image:
	if layer.kind != Layer.Kind.REFERENCE:
		return of_layers(document, [layer], box)
	if layer.reference_image == null or layer.reference_image.is_empty():
		return Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var picture: Image = layer.reference_image.duplicate() as Image
	picture.convert(Image.FORMAT_RGBA8)
	var shape: Vector2 = Vector2(picture.get_size())
	var scale: float = minf(1.0, minf(box.x / shape.x, box.y / shape.y))
	var size: Vector2i = Vector2i((shape * scale).round()).max(Vector2i.ONE)
	if size != picture.get_size():
		picture.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	return picture


## The given layers stacked (bottom first), fitted in `box` with the pixel aspect
## kept. Pixels no layer covers are transparent.
static func of_layers(document: Document, layers: Array[Layer], box: Vector2i) -> Image:
	var shape: Vector2 = Vector2(document.size) * Vector2(maxf(1.0, document.pixel_aspect),
		maxf(1.0, 1.0 / document.pixel_aspect))
	var scale: float = minf(1.0, minf(box.x / shape.x, box.y / shape.y))
	var size: Vector2i = Vector2i((shape * scale).round()).max(Vector2i.ONE)
	var step: Vector2 = Vector2(document.size) / Vector2(size)

	var pictures: Array[PackedByteArray] = []
	for layer: Layer in layers:
		pictures.append(layer.get_image().get_data())
	var palette: Palette = document.get_palette()
	var width: int = document.size.x
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size.x * size.y * 4)
	var to: int = 0
	for y: int in size.y:
		var source_y: int = mini(floori((y + 0.5) * step.y), document.size.y - 1)
		for x: int in size.x:
			var source_x: int = mini(floori((x + 0.5) * step.x), width - 1)
			var at: int = (source_y * width + source_x) * 2
			# The topmost opaque pixel shows.
			for layer: int in range(pictures.size() - 1, -1, -1):
				if pictures[layer][at + 1] != 0:
					var index: int = pictures[layer][at]
					var color: Color = palette.get_color(index) if index < palette.size() else Color.BLACK
					bytes[to] = color.r8
					bytes[to + 1] = color.g8
					bytes[to + 2] = color.b8
					bytes[to + 3] = 255
					break
			to += 4
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, bytes)
