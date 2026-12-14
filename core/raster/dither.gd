class_name Dither
extends RefCounted
## How a brush mixes the primary and secondary indices. Ordered patterns are
## anchored to the canvas origin, so they line up from stroke to stroke.

## SOLID uses the primary index only. CHECKER, BAYER_2 and BAYER_4 mix primary and
## secondary by the density (the share of primary). SPRAY scatters primary pixels
## over the brush at random, by the density.
enum Style { SOLID, CHECKER, BAYER_2, BAYER_4, SPRAY }

const DEFAULT_DENSITY: float = 0.5
const BAYER_2: Array[int] = [0, 2, 3, 1]
const BAYER_4: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


## The ordered-dither threshold at a pixel, from 0 up to below 1. A pixel takes the
## primary index when the density is above its threshold.
static func threshold(style: Style, x: int, y: int) -> float:
	match style:
		Style.CHECKER:
			return 0.25 if (x + y) & 1 == 0 else 0.75
		Style.BAYER_2:
			return (BAYER_2[(y & 1) * 2 + (x & 1)] + 0.5) / 4.0
		Style.BAYER_4:
			return bayer_4(x, y)
		_:
			return 0.0


static func bayer_4(x: int, y: int) -> float:
	return (BAYER_4[(y & 3) * 4 + (x & 3)] + 0.5) / 16.0


## Whether the pixel at (x, y) takes the primary index (else the secondary).
## The checker ignores the density: it is always half and half.
static func is_primary(style: Style, x: int, y: int, density: float = DEFAULT_DENSITY) -> bool:
	match style:
		Style.SOLID, Style.SPRAY:
			return true
		Style.CHECKER:
			return (x + y) & 1 == 0
		_:
			return density > threshold(style, x, y)


## The pixels of a stamp that a spray paints this time: each with chance `density`.
static func sprayed(pixels: Array[Vector2i], density: float, random: RandomNumberGenerator) -> Array[Vector2i]:
	var kept: Array[Vector2i] = []
	for pixel: Vector2i in pixels:
		if random.randf() < density:
			kept.append(pixel)
	return kept
