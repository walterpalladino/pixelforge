class_name PictureImport
extends RefCounted
## Picture files as new documents (File > Import).
##
## Indexed files keep their palette, order and length included (at least two
## entries, enough for every index used), and their cycle ranges and pixel
## aspect (ILBM). The frames of an animated GIF become layers, bottom first, with
## only the first visible. Truecolour pictures (RGBA PNG, JPG, WebP, TGA, 24-bit
## BMP and PCX) get a palette of their own colours when they have at most 256,
## else 256 by median cut (Quantizer); each pixel takes the nearest colour in
## OKLab. Pixels under half opacity become transparent. (M5-15 adds the dialog
## that chooses how.)
##
## Canvases are 8 to 1024 pixels a side: bigger pictures are refused, smaller ones
## sit in the top-left corner of an 8 × 8 canvas.

const OPAQUE_FROM: int = 128


class Outcome:
	extends RefCounted
	var document: Document = null
	## Empty when all went well.
	var error: String = ""
	var warnings: Array[String] = []

	func warn(message: String) -> void:
		if not message.is_empty() and not warnings.has(message):
			warnings.append(message)


static func read(path: String, all_frames: bool = false) -> Outcome:
	return from_contents(PictureFile.read(path, all_frames), path.get_file().get_basename())


static func from_contents(contents: PictureContents, title: String) -> Outcome:
	var outcome: Outcome = Outcome.new()
	if not contents.is_ok():
		outcome.error = contents.error
		return outcome
	for warning: String in contents.warnings:
		outcome.warn(warning)
	var frames: Array[IndexedPicture] = contents.frames
	if contents.truecolor != null:
		frames = [quantized(contents.truecolor, outcome)]
	var size: Vector2i = frames[0].size
	if size.x > Document.MAX_SIDE or size.y > Document.MAX_SIDE:
		outcome.error = "The picture is %d × %d pixels; a document is at most %d × %d." \
			% [size.x, size.y, Document.MAX_SIDE, Document.MAX_SIDE]
		return outcome
	var canvas: Vector2i = Document.clamp_size(size)
	if canvas != size:
		outcome.warn("The picture is smaller than %d × %d pixels: it sits in the top-left corner of the canvas."
			% [Document.MIN_SIDE, Document.MIN_SIDE])
	if frames.size() > Document.MAX_LAYERS:
		outcome.warn("The GIF has %d frames: the first %d became layers." % [frames.size(), Document.MAX_LAYERS])
		frames = frames.slice(0, Document.MAX_LAYERS)

	var colors: PackedColorArray = frames[0].colors.duplicate()
	var needed: int = Palette.MIN_SIZE
	for frame: IndexedPicture in frames:
		needed = maxi(needed, frame.highest_index() + 1)
	while colors.size() < needed:
		colors.append(Color.BLACK)
	var document: Document = Document.new(canvas, Palette.new(colors, title))
	for cycle: CycleRange in frames[0].ranges.slice(0, CycleRangeSet.MAX_RANGES):
		document.cycle_ranges.add(cycle)
	document.pixel_aspect = clampf(frames[0].pixel_aspect, Document.MIN_PIXEL_ASPECT, Document.MAX_PIXEL_ASPECT)
	var layers: Array[Layer] = []
	for at: int in frames.size():
		var layer_name: String = title if frames.size() == 1 else "Frame %d" % (at + 1)
		var layer: Layer = Layer.new(canvas, layer_name if not layer_name.is_empty() else "Background")
		var picture: Image = frames[at].pixels
		if canvas != size:
			picture = IndexImage.create(canvas)
			picture.blit_rect(frames[at].pixels, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
		layer.set_image(picture)
		layer.visible = at == 0
		layer.use_document_ranges = true
		layers.append(layer)
	document.set_layers(layers)
	document.mark_saved("")
	outcome.document = document
	return outcome


## A truecolour picture as indices into a palette made for it.
static func quantized(picture: Image, outcome: Outcome) -> IndexedPicture:
	var rgba: Image = picture
	if picture.get_format() != Image.FORMAT_RGBA8:
		rgba = picture.duplicate() as Image
		rgba.convert(Image.FORMAT_RGBA8)
	var colors: PackedColorArray = Quantizer.palette_for(rgba, Palette.MAX_SIZE)
	var exact: bool = not Quantizer.unique_colors(rgba, Palette.MAX_SIZE).is_empty()
	if not exact:
		outcome.warn("The picture has more than 256 colours: they were reduced to 256.")
	if colors.is_empty():
		colors = PackedColorArray([Color.BLACK, Color.WHITE])
	var size: Vector2i = rgba.get_size()
	var data: PackedByteArray = rgba.get_data()
	var indices: PackedByteArray = PackedByteArray()
	indices.resize(size.x * size.y)
	var coverage: PackedByteArray = PackedByteArray()
	coverage.resize(size.x * size.y)
	# Exact colours by their own value; reduced ones by 5 bits a channel, which
	# keeps the nearest-colour search to at most 32768 colours.
	var found: Dictionary[int, int] = {}
	var partial: bool = false
	for at: int in indices.size():
		var alpha: int = data[at * 4 + 3]
		if alpha > 0 and alpha < 255:
			partial = true
		if alpha < OPAQUE_FROM:
			continue
		var red: int = data[at * 4]
		var green: int = data[at * 4 + 1]
		var blue: int = data[at * 4 + 2]
		var key: int = (red << 16 | green << 8 | blue) if exact else (red >> 3 << 10 | green >> 3 << 5 | blue >> 3)
		if not found.has(key):
			found[key] = Oklab.nearest(Color8(red, green, blue), colors)
		indices[at] = found[key]
		coverage[at] = 255
	if partial:
		outcome.warn("Partly see-through pixels were made fully opaque or fully transparent.")
	return IndexedPicture.from_bytes(size, indices, coverage, colors)
