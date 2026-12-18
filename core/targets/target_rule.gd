class_name TargetRule
extends RefCounted
## One limit a target mode puts on the picture, such as "2 colours in each 8×8
## cell" or "only the first 32 entries". Machines add their own rules by extending
## this class (or CellRule for limits per cell).
##
## Rules check the picture as it will be exported: the visible pixel layers
## stacked, as stored (cycling off), one RG8 picture of index and coverage (see
## TargetCheck.picture_of()). A clear pixel shows the document's background index.
##
## A rule is checked by "places": the smallest pieces that are right or wrong as a
## whole. For cell rules a place is a cell; for a rule where each pixel depends on
## the pixels to its left (Amiga HAM), a place runs to the end of the row.

## As the user sees it ("Colours per cell").
var name: String = ""
## Whether the rule looks at the palette's colours, not only at indices (M7-20:
## HAM6, where a pixel may change one channel of the colour to its left). Such
## rules are checked again when the palette changes; every check, refusal and
## judge gets the colours (`colors`).
var uses_colors: bool = false


## The area to check so that every place touching `area` is checked whole. The
## default keeps the area (each pixel is its own place), within the picture.
func places(area: Rect2i, picture_size: Vector2i) -> Rect2i:
	return area.intersection(Rect2i(Vector2i.ZERO, picture_size))


## The places in `area` that break the rule. `area` holds whole places (see
## places()); `background` is the index clear pixels show; `colors` the palette's
## colours (rules with `uses_colors` need them).
func check(_picture: Image, _background: int, _area: Rect2i,
		_colors: PackedColorArray = PackedColorArray()) -> Array[TargetClash]:
	return []


## Why making `pixel` show `index` is refused (strict mode, M7-03), or an empty
## string when it is allowed. Refused only when it would break a place that is
## right now: a place already broken can still be painted, so it can be mended.
## `shown` is a Callable(x: int, y: int) -> int giving the index each pixel shows
## now (clear pixels already show `background`).
##
## The default checks the pixel's place before and after on a copy of the place
## alone, so it suits rules whose places do not depend on where they sit beyond
## their own alignment (cells, rows). Rules override it to be quicker.
func refusal(shown: Callable, picture_size: Vector2i, background: int, pixel: Vector2i, index: int,
		colors: PackedColorArray = PackedColorArray()) -> String:
	var place: Rect2i = places(Rect2i(pixel, Vector2i.ONE), picture_size)
	var before: Image = Image.create_empty(place.size.x, place.size.y, false, IndexImage.FORMAT)
	for y: int in place.size.y:
		for x: int in place.size.x:
			var shown_index: int = shown.call(place.position.x + x, place.position.y + y)
			before.set_pixel(x, y, IndexImage.encode(shown_index, IndexImage.OPAQUE))
	var whole: Rect2i = Rect2i(Vector2i.ZERO, place.size)
	if not check(before, background, whole, colors).is_empty():
		return ""
	var after: Image = before.duplicate() as Image
	after.set_pixel(pixel.x - place.position.x, pixel.y - place.position.y, IndexImage.encode(index, IndexImage.OPAQUE))
	var broken: Array[TargetClash] = check(after, background, whole, colors)
	return broken[0].message if not broken.is_empty() else ""


## Auto-fix (M7-04): changes pixels of `picture` (the picture as exported, RG8;
## clear pixels show `background`) so the places in `area` stop breaking the
## rule. Written pixels are opaque. `colors` are the palette's colours, for
## choosing the nearest allowed. Returns how many places it changed; the default
## cannot fix and changes nothing.
func fix(_picture: Image, _colors: PackedColorArray, _background: int, _area: Rect2i) -> int:
	return 0


## Conversion (see TargetMode.convert()): chooses the indices of `into` (RG8,
## each pixel already mapped to the first `usable` entries of `colors`, dithered
## as `dithering` says) for the rule's places, looking at the full-colour picture
## `rgb` (RGBA8). The default keeps them.
func convert(_rgb: Image, _colors: PackedColorArray, _usable: int, _background: int, _into: Image,
		_dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE) -> void:
	pass


## The index among `allowed` whose colour looks closest to entry `index`'s.
static func nearest_allowed(index: int, allowed: PackedByteArray, colors: PackedColorArray) -> int:
	var choices: PackedColorArray = PackedColorArray()
	for entry: int in allowed:
		choices.append(colors[entry] if entry < colors.size() else Color.BLACK)
	var wanted: Color = colors[index] if index < colors.size() else Color.BLACK
	return allowed[Oklab.nearest(wanted, choices)]


## The judge of one stroke's writes in strict mode. Rules that can count faster
## than refusal() for each pixel return their own (see RuleJudge).
func judge(shown: Callable, picture_size: Vector2i, background: int,
		colors: PackedColorArray = PackedColorArray()) -> RuleJudge:
	return RuleJudge.new(self, shown, picture_size, background, colors)


## The index shown at `x`, `y` of picture bytes `data` (RG8, `width` wide).
static func index_at(data: PackedByteArray, width: int, x: int, y: int, background: int) -> int:
	var at: int = (y * width + x) * 2
	return data[at] if data[at + 1] != 0 else background
