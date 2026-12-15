class_name FrameCompositor
extends RefCounted
## The picture at document time `t` on the CPU, for export (M3-16): each layer's
## colour cycling and the palette blend evaluated at `t`, the visible non-Reference
## layers stacked, as an RGBA picture or as palette indices.
##
## It repeats the layer shader step for step, in the same whole numbers (see
## CycleMath.mix_channel()), so a frame here equals the frame the canvas shows at
## the same time, to the last bit:
## 1. the palette: the active one, or the blend's two palettes mixed by a weight
##    (entries past a palette's end are black, as in the 256-wide texture);
## 2. per layer, each index shows the slot its first range moves it to, mixed
##    towards the next step's slot for Smooth ranges;
## 3. opaque pixels of upper layers replace those below (coverage is all or nothing).
## `enabled` = false is the canvas with cycling switched off (Tab): no cycling, no
## blend, the active palette alone.

## Entries in a palette texture: every index a pixel can hold.
const WIDTH: int = 256
const OPAQUE_FROM: int = 128


## The 256 colours of the palette at `t`: the blend mixed, before any cycling.
static func palette_at(document: Document, t: float, enabled: bool = true) -> PackedColorArray:
	var shown: PaletteBlend.Sample = document.palette_blend.sample(t) if enabled else null
	var first: Palette = document.get_palette() if shown == null else shown.from
	var second: Palette = first if shown == null else shown.to
	var weight: int = 0 if shown == null else CycleMath.weight_of(shown.factor)
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(WIDTH)
	for index: int in WIDTH:
		colors[index] = CycleMath.mix_colors(_entry(first, index), _entry(second, index), weight)
	return colors


## The colour each of the 256 indices shows on `layer` at `t`, cycling and blend
## applied. All black for Reference layers, which hold no indices.
static func layer_colors(document: Document, layer: Layer, t: float, enabled: bool = true) -> PackedColorArray:
	var palette: PackedColorArray = palette_at(document, t, enabled)
	var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at(CycleMath.effective_ranges(document, layer, enabled), t)
	var colors: PackedColorArray = palette.duplicate()
	for index: int in WIDTH:
		for at: int in uniforms.count():
			var start: int = uniforms.starts[at]
			if index >= start and index <= uniforms.ends[at]:
				var length: int = uniforms.ends[at] - start + 1
				var current: int = start + (index - start + uniforms.offsets[at]) % length
				var next: int = start + (index - start + uniforms.next_offsets[at]) % length
				colors[index] = CycleMath.mix_colors(palette[current], palette[next], uniforms.weights[at])
				break
	return colors


## The index each of the 256 indices shows on `layer` at `t`: Step cycling only,
## since a Smooth blend between two entries is no entry.
static func layer_indices(document: Document, layer: Layer, t: float, enabled: bool = true) -> PackedInt32Array:
	var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at(CycleMath.effective_ranges(document, layer, enabled), t)
	var indices: PackedInt32Array = PackedInt32Array()
	indices.resize(WIDTH)
	for index: int in WIDTH:
		indices[index] = CycleMath.shown_index(index, uniforms)
	return indices


## The frame at `t` as an RGBA8 picture of the document's size: what the canvas
## shows, with alpha 0 where no visible layer has an opaque pixel.
static func rgba_at(document: Document, t: float, enabled: bool = true) -> Image:
	var size: Vector2i = document.size
	var pixels: int = size.x * size.y
	var out: PackedByteArray = PackedByteArray()
	out.resize(pixels * 4)
	for layer: Layer in _shown_layers(document):
		var table: PackedByteArray = _rgb_table(layer_colors(document, layer, t, enabled))
		var data: PackedByteArray = layer.get_image().get_data()
		for at: int in pixels:
			if data[at * 2 + 1] >= OPAQUE_FROM:
				var entry: int = data[at * 2] * 3
				out[at * 4] = table[entry]
				out[at * 4 + 1] = table[entry + 1]
				out[at * 4 + 2] = table[entry + 2]
				out[at * 4 + 3] = 255
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, out)


## The frame at `t` as palette indices (RG8, as layers store them), for indexed
## formats; pair it with palette_at(). Smooth ranges show as Step (see warnings()).
static func indexed_at(document: Document, t: float, enabled: bool = true) -> Image:
	var size: Vector2i = document.size
	var pixels: int = size.x * size.y
	var out: PackedByteArray = PackedByteArray()
	out.resize(pixels * 2)
	for layer: Layer in _shown_layers(document):
		var table: PackedInt32Array = layer_indices(document, layer, t, enabled)
		var data: PackedByteArray = layer.get_image().get_data()
		for at: int in pixels:
			if data[at * 2 + 1] >= OPAQUE_FROM:
				out[at * 2] = table[data[at * 2]]
				out[at * 2 + 1] = IndexImage.OPAQUE
	return Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, out)


## What indexed frames cannot hold exactly, for the export to tell the user.
static func warnings(document: Document) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for cycle: CycleRange in CycleMath.ranges_in_use(document):
		if cycle.mode == CycleRange.Mode.SMOOTH:
			found.append("Smooth cycle ranges are exported as Step in indexed formats.")
			break
	if document.palette_blend.is_shown() and document.palette_blend.count() > 1:
		found.append("Palette blending makes colours no single palette holds: indexed frames each get the palette of their time.")
	return found


## Visible layers holding indices, bottom first.
static func _shown_layers(document: Document) -> Array[Layer]:
	var found: Array[Layer] = []
	for layer: Layer in document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			found.append(layer)
	return found


static func _entry(palette: Palette, index: int) -> Color:
	return palette.get_color(index) if index < palette.size() else Color.BLACK


static func _rgb_table(colors: PackedColorArray) -> PackedByteArray:
	var table: PackedByteArray = PackedByteArray()
	table.resize(colors.size() * 3)
	for index: int in colors.size():
		table[index * 3] = colors[index].r8
		table[index * 3 + 1] = colors[index].g8
		table[index * 3 + 2] = colors[index].b8
	return table
