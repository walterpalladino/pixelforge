class_name GodotExportFixture
extends RefCounted
## The document the Godot asset export is checked with, in the unit tests
## (test_godot_export.gd) and in a real game project (tools/check_godot_export.gd).

## A 10 × 8 document (8 is the smallest side): Background cycling with the document's Forward range, Top
## with its own Smooth ping-pong and Reverse ranges, a hidden layer, a Reference
## layer, and a Day/Night blend.
static func document() -> Document:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in 24:
		colors.append(Color8(index * 10, 240 - index * 9, (index * 53) % 256))
	var doc: Document = Document.create(Vector2i(10, 8), Palette.new(colors, "Day"))
	var bottom: Layer = doc.get_layer(0)
	bottom.name = "Background"
	for y: int in 6:
		for x: int in 10:
			if (x + y) % 7 != 0:
				bottom.set_pixel(x, y, (x + 2 * y) % 24)
	doc.cycle_ranges.add(CycleRange.create(0, 7, 6.0))
	bottom.use_document_ranges = true
	var top: Layer = doc.new_layer("Top")
	for x: int in range(2, 9):
		top.set_pixel(x, 2, 8 + x)
		top.set_pixel(x, 3, 16 + x % 6)
	var smooth: CycleRange = CycleRange.create(8, 15, 3.0, CycleRange.Direction.PING_PONG)
	smooth.mode = CycleRange.Mode.SMOOTH
	top.cycle_ranges.add(smooth)
	top.cycle_ranges.add(CycleRange.create(16, 21, 2.5, CycleRange.Direction.REVERSE))
	doc.add_layer(top)
	var hidden: Layer = doc.new_layer("Hidden")
	hidden.get_image().fill(Color8(3, 255, 0))
	hidden.visible = false
	doc.add_layer(hidden)
	var reference: Layer = doc.new_layer("Ref", Layer.Kind.REFERENCE)
	reference.reference_image = Image.create_empty(10, 8, false, Image.FORMAT_RGBA8)
	doc.add_layer(reference)
	var day: Palette = doc.get_palette()
	var night: Palette = day.clone()
	night.name = "Night"
	for index: int in night.size():
		night.set_color(index, day.get_color(index).darkened(0.6))
	doc.add_palette(night)
	doc.palette_blend.add_stop(PaletteBlend.Stop.new(day, 1.0, 1.5))
	doc.palette_blend.add_stop(PaletteBlend.Stop.new(night, 0.5, 2.0))
	doc.palette_blend.enabled = true
	return doc
