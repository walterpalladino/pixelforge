class_name CanvasPreset
extends RefCounted
## A named document size with its pixel aspect ratio (width over height of one
## pixel), from the GDD's resolution table.

enum Group { LOW, MEDIUM }

var id: StringName
var label: String
var size: Vector2i
var pixel_aspect: float
var group: Group


func _init(preset_id: StringName, preset_label: String, preset_size: Vector2i, aspect: float,
		preset_group: Group) -> void:
	id = preset_id
	label = preset_label
	size = preset_size
	pixel_aspect = aspect
	group = preset_group


## Every preset, low resolutions first.
static func all() -> Array[CanvasPreset]:
	return [
		CanvasPreset.new(&"c64_multicolor", "C64 multicolour", Vector2i(160, 200), 1.87, Group.LOW),
		CanvasPreset.new(&"zx_spectrum", "ZX Spectrum", Vector2i(256, 192), 1.0, Group.LOW),
		CanvasPreset.new(&"c64_hires", "C64 hires", Vector2i(320, 200), 0.94, Group.LOW),
		CanvasPreset.new(&"vga_13h", "VGA mode 13h / Amiga NTSC lowres", Vector2i(320, 200), 0.83, Group.LOW),
		CanvasPreset.new(&"amiga_pal_lowres", "Amiga PAL lowres", Vector2i(320, 256), 1.07, Group.LOW),
		CanvasPreset.new(&"qvga", "QVGA", Vector2i(320, 240), 1.0, Group.LOW),
		CanvasPreset.new(&"wide_320", "16:9 low (320×180)", Vector2i(320, 180), 1.0, Group.LOW),
		CanvasPreset.new(&"wide_384", "16:9 low (384×216)", Vector2i(384, 216), 1.0, Group.LOW),
		CanvasPreset.new(&"ega_hires", "EGA / CGA hires", Vector2i(640, 200), 0.42, Group.MEDIUM),
		CanvasPreset.new(&"amiga_hires_laced", "Amiga hires interlaced", Vector2i(640, 400), 0.83, Group.MEDIUM),
		CanvasPreset.new(&"vga", "VGA", Vector2i(640, 480), 1.0, Group.MEDIUM),
		CanvasPreset.new(&"wide_640", "16:9 medium (640×360)", Vector2i(640, 360), 1.0, Group.MEDIUM),
		CanvasPreset.new(&"svga", "SVGA (800×600)", Vector2i(800, 600), 1.0, Group.MEDIUM),
		CanvasPreset.new(&"xga", "XGA (1024×768)", Vector2i(1024, 768), 1.0, Group.MEDIUM),
	]


## The preset with this id, or null.
static func find(preset_id: StringName) -> CanvasPreset:
	for preset: CanvasPreset in all():
		if preset.id == preset_id:
			return preset
	return null
