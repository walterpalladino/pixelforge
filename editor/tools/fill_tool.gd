class_name FillTool
extends StrokeTool
## Flood fill: the region of pixels matching the clicked one, either touching it
## (contiguous) or anywhere on the layer (global). The region is filled solid, with
## an ordered dither of the two indices, or with a range gradient.
##
## A range gradient runs from the button's index to the other one, through every
## index between them. Drag from the press point to set its direction and length
## (linear) or radius (radial); the fill follows the pointer until release. Until
## the pointer is MIN_GRADIENT_LENGTH from the press point nothing is painted (a
## gradient that short is one hard band), so holding still or a slight wobble
## leaves the layer as it was, and so does a release there.

enum Style { SOLID, CHECKER, BAYER_2, BAYER_4, LINEAR_GRADIENT, RADIAL_GRADIENT }

const STYLE_NAMES: PackedStringArray = ["Solid", "Checker", "Bayer 2×2", "Bayer 4×4", "Linear gradient",
	"Radial gradient"]
const REGION_NAMES: PackedStringArray = ["Contiguous", "Global"]
const REGION_ICONS: PackedStringArray = ["region_contiguous", "region_global"]
## In document pixels.
const MIN_GRADIENT_LENGTH: float = 2.0

var style: Style = Style.SOLID
## Share of the button's index in Bayer dithers, in percent.
var density: int = 50:
	set(value):
		density = clampi(value, 0, 100)
## 0 is contiguous, 1 global.
var region: int = 0:
	set(value):
		region = clampi(value, 0, 1)
## How far an index may differ from the clicked one and still be filled.
var tolerance: int = 0:
	set(value):
		tolerance = clampi(value, 0, 255)

var _runs: Array[Rect2i] = []
## The clicked pixel on the canvas (wrapped in tile mode).
var _origin: Vector2i = Vector2i.ZERO
## The gradient's start and end, for the canvas guide.
var _guide: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	id = &"fill"
	label = "Fill"
	key = KEY_G


func get_options() -> Array[ToolOption]:
	var options: Array[ToolOption] = [
		ToolOption.choice("Style", self, &"style", STYLE_NAMES),
		ToolOption.number("Density", self, &"density", 0, 100, "%"),
		ToolOption.choice("Region", self, &"region", REGION_NAMES, REGION_ICONS),
		ToolOption.number("Tolerance", self, &"tolerance", 0, 255),
	]
	return options


func is_gradient() -> bool:
	return style == Style.LINEAR_GRADIENT or style == Style.RADIAL_GRADIENT


func _begin(pixel: Vector2i) -> void:
	var layer: Layer = _stroke.layer
	_origin = Wrap.point(pixel, layer.get_size()) if _session.tile_mode else pixel
	_runs.clear()
	if layer.has_point(_origin.x, _origin.y):
		var run: Vector2i = Vector2i(_ink(), _other_ink()) if is_gradient() else FloodFill.NO_RUN
		_runs = FloodFill.region(_stroke.get_snapshot(), _origin, region == 0, tolerance, run)
	if is_gradient():
		var start: Vector2 = Vector2(_origin) + Vector2(0.5, 0.5)
		_guide = PackedVector2Array([start, start])
	else:
		_fill(pixel)


func _move(pixel: Vector2i) -> void:
	if is_gradient():
		_stroke.restore()
		if Vector2(pixel - _start).length() >= MIN_GRADIENT_LENGTH:
			_fill(pixel)
		else:
			_guide[1] = _guide[0]


func _end() -> void:
	_runs.clear()
	_guide = PackedVector2Array()
	super()


## The gradient's start and end while a gradient fill is being dragged (none
## when the press found nothing to fill).
func guide_points() -> PackedVector2Array:
	return _guide if is_busy() and not _runs.is_empty() else PackedVector2Array()


func guide_is_radial() -> bool:
	return style == Style.RADIAL_GRADIENT


func _fill(pointer: Vector2i) -> void:
	var ink: int = _ink()
	var other: int = _other_ink()
	match style:
		Style.SOLID:
			for run: Rect2i in _runs:
				_stroke.paint_run(run, ink)
		Style.LINEAR_GRADIENT, Style.RADIAL_GRADIENT:
			var start: Vector2 = Vector2(_origin) + Vector2(0.5, 0.5)
			_guide = PackedVector2Array([start, start + Vector2(pointer - _start)])
			var gradient: RangeGradient = RangeGradient.new(start, _guide[1], ink, other,
				style == Style.RADIAL_GRADIENT)
			for run: Rect2i in _runs:
				var indices: PackedByteArray = PackedByteArray()
				indices.resize(run.size.x)
				for at: int in run.size.x:
					indices[at] = gradient.index_at(Vector2i(run.position.x + at, run.position.y))
				_stroke.paint_row(run.position, indices)
		_:
			var dither: Dither.Style = _dither_style()
			var share: float = density / 100.0
			for run: Rect2i in _runs:
				var indices: PackedByteArray = PackedByteArray()
				indices.resize(run.size.x)
				var y: int = run.position.y
				for at: int in run.size.x:
					var x: int = run.position.x + at
					indices[at] = ink if Dither.is_primary(dither, x, y, share) else other
				_stroke.paint_row(run.position, indices)


func _dither_style() -> Dither.Style:
	match style:
		Style.CHECKER:
			return Dither.Style.CHECKER
		Style.BAYER_2:
			return Dither.Style.BAYER_2
		_:
			return Dither.Style.BAYER_4
