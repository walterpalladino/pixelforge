class_name Oklab
extends RefCounted
## Björn Ottosson's OKLab colour space: distances in it match how different colours
## look, and blends in it keep their brightness and hue. Used for palette gradients
## and sorting, and for nearest-colour matching (palette resize, quantizer in M5).
##
## Colours are sRGB; OKLab values are Vector3(L, a, b) with L from 0 (black) to 1
## (white).


static func from_color(color: Color) -> Vector3:
	return from_linear(linear_of(color))


## The colour in linear light (sRGB primaries, 0 to 1): the space where pixels
## seen together mix, so dithering adds and averages colours here.
static func linear_of(color: Color) -> Vector3:
	return Vector3(_to_linear(color.r), _to_linear(color.g), _to_linear(color.b))


## OKLab of a linear-light colour (see linear_of()).
static func from_linear(linear: Vector3) -> Vector3:
	var r: float = linear.x
	var g: float = linear.y
	var b: float = linear.z
	var l: float = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
	var m: float = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
	var s: float = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
	l = _cube_root(l)
	m = _cube_root(m)
	s = _cube_root(s)
	return Vector3(
		0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


## The sRGB colour, opaque, with channels kept between 0 and 1.
static func to_color(lab: Vector3) -> Color:
	var l: float = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z
	var m: float = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z
	var s: float = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z
	l = l * l * l
	m = m * m * m
	s = s * s * s
	return Color(
		_to_srgb(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
		_to_srgb(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
		_to_srgb(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))


## Whether an OKLab colour can be shown in sRGB without clipping a channel.
static func in_gamut(lab: Vector3, tolerance: float = 0.0001) -> bool:
	var l: float = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z
	var m: float = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z
	var s: float = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z
	l = l * l * l
	m = m * m * m
	s = s * s * s
	var linear: Vector3 = Vector3(
		4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
		-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
		-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
	return linear.x >= -tolerance and linear.y >= -tolerance and linear.z >= -tolerance \
		and linear.x <= 1.0 + tolerance and linear.y <= 1.0 + tolerance and linear.z <= 1.0 + tolerance


## OKLab as lightness, chroma and hue (radians): Vector3(L, C, h).
static func to_lch(lab: Vector3) -> Vector3:
	return Vector3(lab.x, Vector2(lab.y, lab.z).length(), atan2(lab.z, lab.y))


static func from_lch(lch: Vector3) -> Vector3:
	return Vector3(lch.x, lch.y * cos(lch.z), lch.y * sin(lch.z))


## How different two colours look (squared OKLab distance).
static func distance_squared(a: Color, b: Color) -> float:
	return from_color(a).distance_squared_to(from_color(b))


## The colour `weight` of the way from `a` to `b`, blended in OKLab.
static func mix(a: Color, b: Color, weight: float) -> Color:
	return to_color(from_color(a).lerp(from_color(b), weight))


## The index of the colour in `colors` that looks closest to `color`, among the
## first `count` entries (all when -1).
static func nearest(color: Color, colors: PackedColorArray, count: int = -1) -> int:
	var wanted: Vector3 = from_color(color)
	var best: int = 0
	var best_distance: float = INF
	for at: int in colors.size() if count < 0 else mini(count, colors.size()):
		var distance: float = wanted.distance_squared_to(from_color(colors[at]))
		if distance < best_distance:
			best_distance = distance
			best = at
	return best


static func _to_linear(channel: float) -> float:
	var value: float = clampf(channel, 0.0, 1.0)
	return value / 12.92 if value <= 0.04045 else pow((value + 0.055) / 1.055, 2.4)


static func _to_srgb(channel: float) -> float:
	var value: float = clampf(channel, 0.0, 1.0)
	return value * 12.92 if value <= 0.0031308 else 1.055 * pow(value, 1.0 / 2.4) - 0.055


static func _cube_root(value: float) -> float:
	return signf(value) * pow(absf(value), 1.0 / 3.0)
