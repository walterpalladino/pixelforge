class_name Ramp
extends RefCounted
## A colour ramp for pixel art: from a dark shadow through a base colour to a light
## highlight, in evenly looking lightness steps (OKLab). Hue shifting turns each
## step towards a warm hue for highlights and a cool hue for shadows, as painters
## do; saturation fades towards both ends. Greys stay grey.
##
## Set the fields, then call colors(). Colours outside sRGB lose saturation until
## they fit, so no channel is clipped.

## Hue (OKLab, radians) that highlights turn towards: a warm gold. Placed so that
## blues brighten through cyan, and reds and magentas through orange.
const WARM_HUE: float = deg_to_rad(95.0)
## Hue that shadows turn towards: a cool blue-violet. Placed so that yellows and
## reds darken through orange and purple, and greens through teal and blue.
const COOL_HUE: float = deg_to_rad(300.0)
## Below this chroma a colour counts as grey and keeps no hue.
const GREY_CHROMA: float = 0.02
const MIN_STEPS: int = 2
const MAX_STEPS: int = 32

var base: Color = Color(0.6, 0.3, 0.2)
## Number of colours, 2 to 32.
var steps: int = 8:
	set(value):
		steps = clampi(value, MIN_STEPS, MAX_STEPS)
## Which step (0 = darkest) is the base colour; -1 puts it in the middle.
var base_step: int = -1
## Degrees of hue turn per step away from the base.
var hue_shift: float = 8.0:
	set(value):
		hue_shift = clampf(value, 0.0, 60.0)
## OKLab lightness of the darkest and lightest steps, 0 to 1.
var darkest: float = 0.18:
	set(value):
		darkest = clampf(value, 0.0, 1.0)
var lightest: float = 0.95:
	set(value):
		lightest = clampf(value, 0.0, 1.0)
## Saturation of the end steps, as a share of the base colour's: 0 to 1.
var end_saturation: float = 0.6:
	set(value):
		end_saturation = clampf(value, 0.0, 1.0)


## The step the base colour sits at.
func get_base_step() -> int:
	return clampi(base_step, 0, steps - 1) if base_step >= 0 else floori((steps - 1) / 2.0)


## The ramp, darkest first.
func colors() -> PackedColorArray:
	var result: PackedColorArray = PackedColorArray()
	var middle: int = get_base_step()
	var start: Vector3 = Oklab.to_lch(Oklab.from_color(base))
	var grey: bool = start.y < GREY_CHROMA
	for step: int in steps:
		if step == middle:
			result.append(Color(base.r, base.g, base.b))
			continue
		var lighter: bool = step > middle
		# How far towards the end of its side the step lies, 0 to 1.
		var reach: float = float(step - middle) / (steps - 1 - middle) if lighter else float(middle - step) / middle
		var lightness: float = lerpf(start.x, lightest if lighter else darkest, reach)
		var chroma: float = 0.0 if grey else start.y * lerpf(1.0, end_saturation, reach)
		var hue: float = start.z
		if not grey:
			hue = turned(start.z, WARM_HUE if lighter else COOL_HUE, deg_to_rad(hue_shift) * absi(step - middle))
		result.append(Oklab.to_color(_fitted(Vector3(lightness, chroma, hue))))
	return result


## `hue` turned towards `target` by `amount` radians at most, the short way round.
static func turned(hue: float, target: float, amount: float) -> float:
	var difference: float = wrapf(target - hue, -PI, PI)
	return hue + signf(difference) * minf(absf(difference), amount)


## The colour with as much of its chroma as sRGB can show.
static func _fitted(lch: Vector3) -> Vector3:
	if Oklab.in_gamut(Oklab.from_lch(lch)):
		return Oklab.from_lch(lch)
	var low: float = 0.0
	var high: float = lch.y
	for attempt: int in 16:
		var middle: float = (low + high) / 2.0
		if Oklab.in_gamut(Oklab.from_lch(Vector3(lch.x, middle, lch.z))):
			low = middle
		else:
			high = middle
	return Oklab.from_lch(Vector3(lch.x, low, lch.z))
