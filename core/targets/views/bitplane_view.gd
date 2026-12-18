class_name BitplaneView
extends AttributeView
## A bitplane machine's picture as it stores it (M7-19, the Amiga): each pixel's
## index is one bit in each of `planes` bitplanes, bit n in plane n.
## - All planes (`plane` -1, "Bitplanes"): each pixel's index as a grey, entry 0
##   black and the mode's last entry white; pixels past the mode's colours (more
##   planes than it has) red.
## - One plane (`plane` 0 to planes − 1, "Plane 2"): white where the plane's bit is
##   set, black where it is not.
## Fields per pixel: the index, then each plane's bit. Views per pixel cannot be
## painted: the pixels are the planes. `reports_usage`: the editor adds how many
## entries the active layer uses (EditorSession.describe_entry_usage()).

## Exact in 8 bits, as the RGBA8 picture keeps it.
const PAST_LIMIT: Color = Color(230.0 / 255.0, 26.0 / 255.0, 26.0 / 255.0)
const SET: Color = Color.WHITE
const CLEAR: Color = Color.BLACK

var planes: int
## The plane shown, or -1 for all.
var plane: int


func _init(plane_count: int, shown_plane: int = -1) -> void:
	planes = clampi(plane_count, 1, 8)
	plane = shown_plane if shown_plane >= 0 and shown_plane < planes else -1
	super(&"bitplanes" if plane < 0 else StringName("plane_%d" % plane),
		"Bitplanes" if plane < 0 else "Plane %d" % plane)
	reports_usage = true


## The view of every plane, then one per plane.
static func all_of(plane_count: int) -> Array[AttributeView]:
	var views: Array[AttributeView] = [BitplaneView.new(plane_count)]
	for at: int in plane_count:
		views.append(BitplaneView.new(plane_count, at))
	return views


func fields() -> Array[AttributeField]:
	var found: Array[AttributeField] = [AttributeField.new(&"index", "Index", AttributeField.Kind.NUMBER,
		(1 << planes) - 1)]
	for at: int in planes:
		found.append(AttributeField.new(StringName("plane_%d" % at), "Plane %d" % at, AttributeField.Kind.FLAG))
	return found


func values(shown: AttributePicture, pixel: Vector2i) -> PackedInt32Array:
	var index: int = shown.index_at(pixel.x, pixel.y)
	var found: PackedInt32Array = PackedInt32Array([index])
	for at: int in planes:
		found.append((index >> at) & 1)
	return found


## "Index 21, planes 10101" (the highest plane first), or for one plane
## "Plane 2: 1 (index 21)"; an index past the planes says so.
func describe(shown: AttributePicture, pixel: Vector2i) -> String:
	var index: int = shown.index_at(pixel.x, pixel.y)
	if index >= 1 << planes:
		return "Index %d: past the %d planes" % [index, planes]
	if plane >= 0:
		return "Plane %d: %d (index %d)" % [plane, (index >> plane) & 1, index]
	var bits: String = ""
	for at: int in range(planes - 1, -1, -1):
		bits += str((index >> at) & 1)
	return "Index %d, planes %s" % [index, bits]


func render(shown: AttributePicture, area: Rect2i, into: Image) -> void:
	var top: float = float((1 << planes) - 1)
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			var index: int = shown.index_at(x, y)
			var color: Color
			if index >= 1 << planes:
				color = PAST_LIMIT
			elif plane >= 0:
				color = SET if (index >> plane) & 1 else CLEAR
			else:
				var level: float = index / top
				color = Color(level, level, level)
			into.set_pixel(x, y, color)
