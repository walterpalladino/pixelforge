class_name Thumbnail
extends RefCounted
## A small picture of a document, to recognise its file by. It samples one document
## pixel per thumbnail pixel (nearest), so it stays quick for 32 layers at
## 1024×1024. Pixel aspect is kept; cycling is not applied (the colours at time 0).

## The thumbnail fits in this box.
const MAX_SIZE: Vector2i = Vector2i(256, 256)


static func of(document: Document) -> Image:
	var shape: Vector2 = Vector2(document.size) * Vector2(maxf(1.0, document.pixel_aspect),
		maxf(1.0, 1.0 / document.pixel_aspect))
	var scale: float = minf(1.0, minf(MAX_SIZE.x / shape.x, MAX_SIZE.y / shape.y))
	var size: Vector2i = Vector2i((shape * scale).round()).max(Vector2i.ONE)
	var step: Vector2 = Vector2(document.size) / Vector2(size)

	var layers: Array[PackedByteArray] = []
	for layer: Layer in document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			layers.append(layer.get_image().get_data())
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
			for layer: int in range(layers.size() - 1, -1, -1):
				if layers[layer][at + 1] != 0:
					var index: int = layers[layer][at]
					var color: Color = palette.get_color(index) if index < palette.size() else Color.BLACK
					bytes[to] = color.r8
					bytes[to + 1] = color.g8
					bytes[to + 2] = color.b8
					bytes[to + 3] = 255
					break
			to += 4
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, bytes)
