class_name PictureExport
extends RefCounted
## Exports a document as picture files. Frames come from FrameCompositor, so a
## file shows what the canvas shows at the same time: visible layers, Reference
## layers left out, cycling and the palette blend evaluated at `t`.
##
## Indexed formats (PNG, GIF, ILBM, BMP, PCX) get the palette at full length and
## the indices as stacked. Transparent pixels:
## - ILBM keeps them in a mask plane;
## - PNG and GIF get one extra palette entry for them while the palette has fewer
##   than 256 colours;
## - otherwise (BMP, PCX, or a full palette) they are filled with `fill_index`,
##   with a warning. fill_reason() tells beforehand, so the user can pick the index.
##
## Palette blending: indexed exports either bake it (`palette` = BAKED, each frame
## with the palette of its time) or use one of the document's palettes throughout
## (`palette` = its number), leaving the blend out. Either way they warn.
##
## ILBM writes the document's cycle ranges as CRNG chunks, over the picture with
## cycling stopped, when every layer cycles the same way (see ilbm_cycling());
## otherwise it can only hold the picture at `t`, without cycling.
##
## Animated GIF and sprite sheets bake the cycling loop (CycleMath.loop_length(),
## at most 600 frames at 60 per second).

const MAX_SHEET_SIDE: int = 16384
## Shortest GIF frame, in hundredths of a second: viewers slow down anything shorter.
const SHORTEST_DELAY: int = 2
## `palette` value: the colours as the canvas shows them, the blend included.
const BAKED: int = -1


class Outcome:
	extends RefCounted
	## Empty when all went well.
	var error: String = ""
	var warnings: Array[String] = []
	## The files written.
	var files: PackedStringArray = PackedStringArray()

	func warn(message: String) -> void:
		if not message.is_empty() and not warnings.has(message):
			warnings.append(message)

	func is_ok() -> bool:
		return error.is_empty()


## What an ILBM can say about the document's cycling.
class IlbmCycling:
	extends RefCounted
	## The ranges to write as CRNG.
	var ranges: Array[CycleRange] = []
	## Why the layers' cycling cannot be written; empty when it can.
	var problems: PackedStringArray = PackedStringArray()


## The indexed frame at `t`: the stacked indices (Smooth ranges as Step) and the
## palette of that time (or document palette number `palette`), at that palette's length.
static func frame_at(document: Document, t: float, enabled: bool = true, palette: int = BAKED) -> IndexedPicture:
	var picture: IndexedPicture = IndexedPicture.new()
	picture.size = document.size
	picture.pixels = FrameCompositor.indexed_at(document, t, enabled)
	var source: Palette = _chosen(document, palette)
	var count: int = maxi(source.size(), picture.highest_index() + 1)
	picture.colors = _colors_at(document, t, enabled, palette).slice(0, count)
	picture.pixel_aspect = document.pixel_aspect
	return picture


## Whether the document's palette blend changes the colours, so indexed exports
## must bake it or pick one palette.
static func blends(document: Document) -> bool:
	return CycleMath.blend_seconds(document) > 0.0 or (document.palette_blend.is_shown()
		and document.palette_blend.get_stop(0).palette != document.get_palette())


## Why transparent pixels would be filled in a `format` file, or "" when they are
## kept or there are none. `palette` as in write_picture().
static func fill_reason(document: Document, format: PictureFile.Format, palette: int = BAKED) -> String:
	if format == PictureFile.Format.ILBM:
		return ""
	var picture: IndexedPicture = frame_at(document, 0.0, false, palette)
	if not picture.has_transparency():
		return ""
	var format_name: String = PictureFile.NAMES[format]
	if not PictureFile.needs_transparent_entry(format):
		return "%s cannot keep transparent pixels." % format_name
	if picture.colors.size() >= Palette.MAX_SIZE:
		return "All 256 colours are in use, so the %s has no entry left for transparency." % format_name
	return ""


## An indexed picture file (format by extension) of the frame at `t`. For ILBM,
## `cycling` writes the cycle ranges when the layers allow it. `palette`: BAKED,
## or the number of the document palette to use instead of the blend.
static func write_picture(document: Document, path: String, t: float, fill_index: int,
		cycling: bool = true, palette: int = BAKED) -> Outcome:
	var outcome: Outcome = Outcome.new()
	var format: int = PictureFile.format_for(path)
	if format < 0:
		outcome.error = "PixelForge cannot export \"%s\" files." % path.get_extension()
		return outcome
	var picture: IndexedPicture = null
	var cycles: IlbmCycling = ilbm_cycling(document)
	if format == PictureFile.Format.ILBM and cycling and cycles.problems.is_empty():
		# The picture with cycling stopped, in the colours of `t`.
		picture = frame_at(document, 0.0, false, palette)
		picture.colors = _colors_at(document, t, true, palette).slice(0, picture.colors.size())
		picture.ranges = cycles.ranges
	else:
		picture = frame_at(document, t, true, palette)
	_warn_indexed(document, palette, outcome)
	var pictures: Array[IndexedPicture] = [picture]
	_settle_transparency(pictures, format as PictureFile.Format, fill_index, outcome)
	_save(PictureFile.encode(picture, format as PictureFile.Format), path, outcome)
	return outcome


## The frame at `t` as an RGBA PNG, colours exactly as on screen (Smooth too).
static func write_rgba_png(document: Document, path: String, t: float) -> Outcome:
	var outcome: Outcome = Outcome.new()
	_save(FrameCompositor.rgba_at(document, t).save_png_to_buffer(), path, outcome)
	return outcome


## Each Pixel and Text layer (hidden ones too) as an RGBA PNG at `t`, named after
## the path: "name_01_Layer.png", numbered from the bottom.
static func write_layer_pngs(document: Document, path: String, t: float) -> Outcome:
	var outcome: Outcome = Outcome.new()
	var number: int = 0
	for layer: Layer in document.get_layers():
		if layer.kind == Layer.Kind.REFERENCE:
			continue
		number += 1
		var file: String = layer_file_name(path, number, layer.name)
		_save(layer_rgba(document, layer, t).save_png_to_buffer(), file, outcome)
		if not outcome.is_ok():
			return outcome
	if number == 0:
		outcome.error = "The document has no layers to export."
	return outcome


static func layer_file_name(path: String, number: int, layer_name: String) -> String:
	var safe: String = layer_name.validate_filename().replace(" ", "_")
	return "%s_%02d_%s.png" % [path.get_basename(), number, safe if not safe.is_empty() else "Layer"]


## One layer's pixels in the colours it shows at `t`; transparent elsewhere.
static func layer_rgba(document: Document, layer: Layer, t: float) -> Image:
	var colors: PackedColorArray = FrameCompositor.layer_colors(document, layer, t)
	var data: PackedByteArray = layer.get_image().get_data()
	var out: PackedByteArray = PackedByteArray()
	out.resize(data.size() * 2)
	for at: int in range(0, data.size(), 2):
		if data[at + 1] >= FrameCompositor.OPAQUE_FROM:
			var color: Color = colors[data[at]]
			out[at * 2] = color.r8
			out[at * 2 + 1] = color.g8
			out[at * 2 + 2] = color.b8
			out[at * 2 + 3] = 255
	var size: Vector2i = layer.get_size()
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, out)


## The cycling loop as an animated GIF: one frame per change, each shown as long
## as the canvas shows it (in GIF's hundredths of a second). `palette` as in
## write_picture(); with one palette the loop leaves the blend out.
static func write_animated_gif(document: Document, path: String, fill_index: int, palette: int = BAKED) -> Outcome:
	var outcome: Outcome = Outcome.new()
	var loop: CycleMath.LoopLength = loop_of(document, palette == BAKED)
	outcome.warn(loop.warning())
	_warn_indexed(document, palette, outcome)
	var frames: Array[IndexedPicture] = []
	var starts: PackedInt32Array = PackedInt32Array()
	for step: int in loop.frames:
		var picture: IndexedPicture = frame_at(document, float(step) / CycleMath.FRAME_RATE, true, palette)
		var now: int = _hundredths(step)
		if not frames.is_empty():
			var last: IndexedPicture = frames[frames.size() - 1]
			if IndexImage.same(last.pixels, picture.pixels) and last.colors == picture.colors:
				continue
			# Too short to show: the newer picture takes its place.
			if now - starts[starts.size() - 1] < SHORTEST_DELAY:
				frames[frames.size() - 1] = picture
				continue
			last.delay = now - starts[starts.size() - 1]
		frames.append(picture)
		starts.append(now)
	var final: IndexedPicture = frames[frames.size() - 1]
	final.delay = maxi(_hundredths(loop.frames) - starts[starts.size() - 1], SHORTEST_DELAY)
	_settle_transparency(frames, PictureFile.Format.GIF, fill_index, outcome)
	_save(GifCodec.write(frames, true), path, outcome)
	return outcome


## The cycling loop as one PNG, frames side by side (a strip) or in a grid about
## as wide as high, plus a JSON file beside it ("name.json") giving each frame's
## place and duration. Frames that do not change are joined.
static func write_sprite_sheet(document: Document, path: String, grid: bool) -> Outcome:
	var outcome: Outcome = Outcome.new()
	var loop: CycleMath.LoopLength = loop_of(document)
	outcome.warn(loop.warning())
	var pictures: Array[Image] = []
	var lengths: PackedInt32Array = PackedInt32Array()
	for step: int in loop.frames:
		var picture: Image = FrameCompositor.rgba_at(document, float(step) / CycleMath.FRAME_RATE)
		if not pictures.is_empty() and pictures[pictures.size() - 1].get_data() == picture.get_data():
			lengths[lengths.size() - 1] += 1
			continue
		pictures.append(picture)
		lengths.append(1)
	var size: Vector2i = document.size
	var count: int = pictures.size()
	var columns: int = columns_for(count, size) if grid else count
	if columns == 0 or columns * size.x > MAX_SHEET_SIDE:
		outcome.error = "The sprite sheet would be wider than %d pixels: use a grid, or make the loop shorter." \
			% MAX_SHEET_SIDE
		return outcome
	var rows: int = ceili(float(count) / columns)
	var sheet: Image = Image.create_empty(columns * size.x, rows * size.y, false, Image.FORMAT_RGBA8)
	var frames: Array[Dictionary] = []
	for index: int in count:
		@warning_ignore("integer_division")
		var at: Vector2i = Vector2i(index % columns, index / columns) * size
		sheet.blit_rect(pictures[index], Rect2i(Vector2i.ZERO, size), at)
		frames.append({"x": at.x, "y": at.y, "w": size.x, "h": size.y, "duration_ms": _milliseconds(lengths[index])})
	_save(sheet.save_png_to_buffer(), path, outcome)
	if not outcome.is_ok():
		return outcome
	var json: String = JsonWriter.write({
		"image": path.get_file(),
		"frame_width": size.x,
		"frame_height": size.y,
		"columns": columns,
		"rows": rows,
		"loop_ms": _milliseconds(loop.frames),
		"frames": frames,
	})
	_save(json.to_utf8_buffer(), sheet_json_path(path), outcome)
	return outcome


static func sheet_json_path(path: String) -> String:
	return path.get_basename() + ".json"


## Columns that make a sheet of `count` frames about square, or 0 when it would
## pass MAX_SHEET_SIDE.
static func columns_for(count: int, size: Vector2i) -> int:
	var columns: int = clampi(ceili(sqrt(float(count) * size.y / size.x)), 1, count)
	@warning_ignore("integer_division")
	columns = mini(columns, MAX_SHEET_SIDE / size.x)
	if columns == 0 or ceili(float(count) / columns) * size.y > MAX_SHEET_SIDE:
		return 0
	return columns


static func loop_of(document: Document, blended: bool = true) -> CycleMath.LoopLength:
	return CycleMath.loop_length(CycleMath.ranges_in_use(document),
		CycleMath.blend_seconds(document) if blended else 0.0)


## The ranges an ILBM can carry. Every visible layer must cycle the same way:
## all with the document's ranges (written as they are, inactive ones too), or
## all with equal ranges of their own. Ping-pong has no CRNG flag.
static func ilbm_cycling(document: Document) -> IlbmCycling:
	var result: IlbmCycling = IlbmCycling.new()
	var shown: Array[Layer] = []
	for layer: Layer in document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			shown.append(layer)
	if shown.is_empty():
		return result
	var all_document: bool = true
	for layer: Layer in shown:
		if not layer.use_document_ranges or not layer.cycling_enabled:
			all_document = false
	if all_document:
		for cycle: CycleRange in document.cycle_ranges.get_ranges():
			result.ranges.append(cycle.clone())
	else:
		var first: Array[CycleRange] = CycleMath.effective_ranges(document, shown[0])
		for layer: Layer in shown:
			if not _same_ranges(CycleMath.effective_ranges(document, layer), first):
				result.problems.append("The layers cycle with different ranges, and an ILBM file holds one set for the whole picture.")
				break
		for cycle: CycleRange in first:
			result.ranges.append(cycle.clone())
	for cycle: CycleRange in result.ranges:
		if cycle.active and cycle.direction == CycleRange.Direction.PING_PONG:
			result.problems.append("Ping-pong cycle ranges cannot be stored in an ILBM file.")
			break
	return result


static func _same_ranges(a: Array[CycleRange], b: Array[CycleRange]) -> bool:
	if a.size() != b.size():
		return false
	for at: int in a.size():
		if not a[at].equals(b[at]):
			return false
	return true


## Gives transparent pixels a palette entry, keeps them (ILBM), or fills them.
static func _settle_transparency(pictures: Array[IndexedPicture], format: PictureFile.Format, fill_index: int,
		outcome: Outcome) -> void:
	var transparent: bool = false
	for picture: IndexedPicture in pictures:
		if picture.has_transparency():
			transparent = true
			break
	if not transparent or format == PictureFile.Format.ILBM:
		return
	var format_name: String = PictureFile.NAMES[format]
	if PictureFile.needs_transparent_entry(format):
		var free: bool = true
		for picture: IndexedPicture in pictures:
			if picture.colors.size() >= Palette.MAX_SIZE:
				free = false
		if free:
			for picture: IndexedPicture in pictures:
				picture.transparent_index = picture.colors.size()
			return
		outcome.warn("All 256 colours are in use, so the %s has no entry left for transparency: " % format_name
			+ "transparent pixels were filled with index %d." % fill_index)
	else:
		outcome.warn("%s cannot keep transparent pixels: they were filled with index %d." % [format_name, fill_index])
	var last: int = pictures[0].colors.size() - 1
	if fill_index > last:
		outcome.warn("Index %d is past the palette's end, so it shows as black." % fill_index)
	for picture: IndexedPicture in pictures:
		var data: PackedByteArray = picture.pixels.get_data()
		for at: int in range(0, data.size(), 2):
			if data[at + 1] == 0:
				data[at] = fill_index
				data[at + 1] = IndexImage.OPAQUE
		picture.pixels = Image.create_from_data(picture.size.x, picture.size.y, false, IndexImage.FORMAT, data)


## What indexed frames cannot hold, for the choice of `palette`.
static func _warn_indexed(document: Document, palette: int, outcome: Outcome) -> void:
	for warning: String in FrameCompositor.warnings(document):
		if palette == BAKED or not warning.begins_with("Palette blending"):
			outcome.warn(warning)
	if palette != BAKED and blends(document):
		outcome.warn("Palette blending was left out: the file uses the \"%s\" palette throughout."
			% _chosen(document, palette).name)


static func _chosen(document: Document, palette: int) -> Palette:
	return document.get_palette() if palette == BAKED else document.get_palette_at(palette)


## The 256 colours of `t`: the blend's mix, or document palette `palette` padded with black.
static func _colors_at(document: Document, t: float, enabled: bool, palette: int) -> PackedColorArray:
	if palette == BAKED:
		return FrameCompositor.palette_at(document, t, enabled)
	var colors: PackedColorArray = document.get_palette_at(palette).get_colors()
	colors.resize(FrameCompositor.WIDTH)
	for index: int in range(document.get_palette_at(palette).size(), FrameCompositor.WIDTH):
		colors[index] = Color.BLACK
	return colors


static func _save(bytes: PackedByteArray, path: String, outcome: Outcome) -> void:
	var problem: String = PictureFile.save_bytes(bytes, path)
	if problem.is_empty():
		outcome.files.append(path)
	else:
		outcome.error = problem


static func _hundredths(step: int) -> int:
	return roundi(step * 100.0 / CycleMath.FRAME_RATE)


static func _milliseconds(steps: int) -> int:
	return roundi(steps * 1000.0 / CycleMath.FRAME_RATE)
