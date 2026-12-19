class_name PictureImport
extends RefCounted
## Picture files as new documents (File > Import).
##
## Indexed files keep their palette, order and length included (at least two
## entries, enough for every index used), and their cycle ranges and pixel
## aspect (ILBM). The frames of an animated GIF become layers, bottom first, with
## only the first visible.
##
## Truecolour pictures (RGBA PNG, JPG, WebP, TGA, 24-bit BMP and PCX) go through
## convert_picture() with Options chosen in the truecolour import dialog (M5-15):
## - MAP: to the current palette, nearest colour in OKLab (ColorMapper), with the
##   chosen dithering;
## - GENERATE: a palette of `count` colours (Quantizer: the picture's own colours
##   when they fit, else median cut), keeping the current palette's first `keep`
##   entries; then mapped the same way.
## Pixels under half opacity become transparent. read() without options takes
## GENERATE, 256 colours, nothing kept, no dithering.
## Before either, source() scales the picture (Options.scale, smoothly when
## shrinking) and, with dithering and Options.prepare, gets it ready for it
## (PicturePrep: hard edges, contrast and saturation raised), so the palette is
## chosen for, and the dithering works on, the picture as it will be.
##
## Canvases are 8 to 1280 pixels a side (Document.MAX_SIDE): bigger pictures are refused, smaller ones
## sit in the top-left corner of an 8 × 8 canvas.

const OPAQUE_FROM: int = 128
## The smallest Options.scale.
const MIN_SCALE: float = 0.05


enum Mode { MAP, GENERATE }
enum Target { DOCUMENT, LAYER }

const MODE_NAMES: PackedStringArray = ["Map to current palette", "Generate palette"]
const TARGET_NAMES: PackedStringArray = ["New document", "New layer"]


## How a truecolour picture becomes indices.
class Options:
	extends RefCounted
	var mode: Mode = Mode.GENERATE
	## Colours to generate, kept ones included (2–256).
	var count: int = Palette.MAX_SIZE
	## How many of the current palette's first entries stay (GENERATE).
	var keep: int = 0
	var dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE
	var target: Target = Target.DOCUMENT
	## The picture's size as imported, as a share of its own (0.05-1).
	var scale: float = 1.0
	## With dithering, prepare the picture for it (PicturePrep).
	var prepare: bool = true

	## Whether the picture is prepared (PicturePrep) before it is converted.
	func prepares() -> bool:
		return prepare and dithering != ColorMapper.Dithering.NONE


## A converted picture: indices and the palette they index.
class Conversion:
	extends RefCounted
	var picture: IndexedPicture
	var warnings: Array[String] = []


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
	var title: String = path.get_file().get_basename()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var extension: String = path.get_extension().to_lower()
	for profile: TargetProfile in TargetProfiles.all():
		for format: TargetExporter in profile.exporters:
			if not bytes.is_empty() and format.can_read() and format.recognizes(bytes, extension):
				return from_target(format.read(bytes), profile, title)
	return from_contents(PictureFile.read(path, all_frames), title)


## A machine's own file (M7-09: a ZX Spectrum .scr) as a document of its mode:
## its size, palette, target and per-cell attributes.
static func from_target(read: TargetImport, profile: TargetProfile, title: String) -> Outcome:
	var outcome: Outcome = Outcome.new()
	if not read.is_ok():
		outcome.error = read.error
		return outcome
	for warning: String in read.warnings:
		outcome.warn(warning)
	outcome.document = read.make_document(profile, title)
	if outcome.document == null:
		outcome.error = "%s has no such mode." % profile.name
	return outcome


## The target a picture read from a common format was made for (TargetProfile.
## target_of(): an Extra Half-Brite ILBM), or null.
static func target_of(picture: IndexedPicture) -> TargetProfiles.Choice:
	for profile: TargetProfile in TargetProfiles.all():
		var ids: PackedStringArray = profile.target_of(picture)
		if ids.size() == 2:
			var choice: TargetProfiles.Choice = TargetProfiles.Choice.new()
			choice.profile = profile
			choice.mode = profile.get_mode(StringName(ids[0]))
			choice.screen = choice.mode.get_screen(StringName(ids[1])) if choice.mode != null else null
			if choice.screen != null:
				return choice
	return null


## The import dialog's filters: every picture format, and the machines' own
## formats that can be read.
static func import_filters() -> PackedStringArray:
	var extensions: PackedStringArray = PackedStringArray()
	var own: PackedStringArray = PackedStringArray()
	for profile: TargetProfile in TargetProfiles.all():
		for format: TargetExporter in profile.exporters:
			if format.can_read() and not extensions.has("*." + format.extension):
				extensions.append("*." + format.extension)
				own.append(format.filter())
	var filters: PackedStringArray = PackedStringArray()
	for filter: String in PictureFile.IMPORT_FILTERS:
		var parts: PackedStringArray = filter.split(" ; ")
		var patterns: PackedStringArray = PackedStringArray([parts[0]])
		patterns.append_array(extensions)
		filters.append(", ".join(patterns) + " ; " + parts[1])
	filters.append_array(own)
	return filters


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

	var target: TargetProfiles.Choice = target_of(frames[0]) if frames.size() == 1 and contents.truecolor == null else null
	# The colours the machine shows from the file's (M7-28: the VGA's value >> 2).
	var colors: PackedColorArray = target.profile.file_colors(frames[0]) if target != null \
		else frames[0].colors.duplicate()
	var needed: int = Palette.MIN_SIZE
	for frame: IndexedPicture in frames:
		needed = maxi(needed, frame.highest_index() + 1)
	while colors.size() < needed:
		colors.append(Color.BLACK)
	var palette: Palette = Palette.new(colors, title)
	if target != null:
		# The machine's own palette rules (M7-17: Extra Half-Brite's halves at 4 bits).
		palette = target.mode.fitted_palette(palette)
	var document: Document = Document.new(canvas, palette)
	for cycle: CycleRange in frames[0].ranges.slice(0, CycleRangeSet.MAX_RANGES):
		document.cycle_ranges.add(cycle)
	document.pixel_aspect = clampf(frames[0].pixel_aspect, Document.MIN_PIXEL_ASPECT, Document.MAX_PIXEL_ASPECT)
	if target != null:
		document.pixel_aspect = target.screen.pixel_aspect
		document.set_target(target.profile.id, target.mode.id, target.screen.id)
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


## A truecolour picture as indices, by `options`; `palette` is the current one
## (MAP maps to it, GENERATE keeps its first entries). Colours are snapped to
## `bit_depth`.
static func convert_picture(picture: Image, options: Options, palette: PackedColorArray,
		bit_depth: int = Palette.DEFAULT_BIT_DEPTH) -> Conversion:
	var rgba: Image = source(picture, options)
	var chosen: Conversion = choose_colors(rgba, options, palette, bit_depth)
	return map_picture(rgba, chosen.picture.colors, options.dithering, chosen.warnings)


## The picture as it is converted: at `options.scale` of its size (shrunk with a
## smooth filter) and, when options.prepares(), ready for dithering
## (PicturePrep.prepared()). RGBA8.
static func source(picture: Image, options: Options) -> Image:
	var size: Vector2i = size_of(picture.get_size(), options.scale)
	if options.prepares():
		return PicturePrep.prepared(picture, size)
	return PicturePrep.downscaled(picture, size)


## A picture's size at `scale` of `size` (at least 1 × 1).
static func size_of(size: Vector2i, scale: float) -> Vector2i:
	var factor: float = clampf(scale, MIN_SCALE, 1.0)
	return Vector2i(maxi(1, roundi(size.x * factor)), maxi(1, roundi(size.y * factor)))


## The palette `options` give for a picture, as a conversion without pixels
## (`picture.colors` and the warnings).
static func choose_colors(picture: Image, options: Options, palette: PackedColorArray,
		bit_depth: int = Palette.DEFAULT_BIT_DEPTH) -> Conversion:
	var conversion: Conversion = Conversion.new()
	var rgba: Image = _rgba(picture)
	var colors: PackedColorArray = palette.duplicate()
	if options.mode == Mode.GENERATE:
		var keep: PackedColorArray = palette.slice(0, clampi(options.keep, 0, palette.size()))
		var count: int = clampi(options.count, maxi(Palette.MIN_SIZE, keep.size()), Palette.MAX_SIZE)
		colors = Quantizer.palette_for(rgba, count, keep)
		var own: PackedColorArray = Quantizer.unique_colors(rgba, Palette.MAX_SIZE + keep.size())
		var fresh: int = 0
		for color: Color in own:
			if not keep.has(color):
				fresh += 1
		if (own.is_empty() and _has_opaque(rgba)) or fresh > count - keep.size():
			conversion.warnings.append("The picture has more colours than the palette holds: they were reduced to %d." % count)
		for at: int in range(keep.size(), colors.size()):
			colors[at] = Palette.snap(colors[at], bit_depth)
		while colors.size() < Palette.MIN_SIZE:
			colors.append(Color.BLACK)
	if _has_partial_alpha(rgba):
		conversion.warnings.append("Partly see-through pixels were made fully opaque or fully transparent.")
	conversion.picture = IndexedPicture.new()
	conversion.picture.colors = colors
	return conversion


## A picture mapped to `colors` (nearest in OKLab, with `dithering`).
static func map_picture(picture: Image, colors: PackedColorArray, dithering: ColorMapper.Dithering,
		warnings: Array[String] = []) -> Conversion:
	var conversion: Conversion = Conversion.new()
	var rgba: Image = _rgba(picture)
	var made: IndexedPicture = IndexedPicture.new()
	made.size = rgba.get_size()
	made.pixels = ColorMapper.new(colors).map(rgba, dithering)
	made.colors = colors
	conversion.picture = made
	conversion.warnings = warnings.duplicate()
	return conversion


static func _rgba(picture: Image) -> Image:
	if picture.get_format() == Image.FORMAT_RGBA8:
		return picture
	var rgba: Image = picture.duplicate() as Image
	rgba.convert(Image.FORMAT_RGBA8)
	return rgba


## A truecolour picture as indices into a palette made for it (the defaults of Options).
static func quantized(picture: Image, outcome: Outcome) -> IndexedPicture:
	var conversion: Conversion = convert_picture(picture, Options.new(), PackedColorArray())
	for warning: String in conversion.warnings:
		outcome.warn(warning)
	return conversion.picture


static func _has_opaque(rgba: Image) -> bool:
	var data: PackedByteArray = rgba.get_data()
	for at: int in range(3, data.size(), 4):
		if data[at] >= OPAQUE_FROM:
			return true
	return false


static func _has_partial_alpha(rgba: Image) -> bool:
	var data: PackedByteArray = rgba.get_data()
	for at: int in range(3, data.size(), 4):
		if data[at] > 0 and data[at] < 255:
			return true
	return false
