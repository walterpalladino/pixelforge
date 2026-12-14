class_name PaletteBlend
extends RefCounted
## Palette blending (time of day): a looping timeline of the document's palettes.
## Each stop holds its palette for `hold` seconds, then fades into the next stop's
## palette over `fade` seconds; the last stop fades back into the first. For
## example Day (hold 4, fade 2), Dusk (hold 1, fade 2), Night (hold 4, fade 2)
## loops every 15 seconds.
##
## Stops name palettes by reference, so reordering the document's palettes keeps
## them; the document drops the stops of a palette it removes. Emits `changed`
## after every edit. The time is CycleClock's, so blending, cycling, scrubbing and
## export all agree.

signal changed

const MAX_STOPS: int = 16
const MAX_SECONDS: float = 600.0
const DEFAULT_HOLD: float = 4.0
const DEFAULT_FADE: float = 2.0


## One palette on the timeline.
class Stop:
	extends RefCounted
	var palette: Palette
	## Seconds showing this palette alone.
	var hold: float
	## Seconds blending from this palette into the next stop's.
	var fade: float

	func _init(shown: Palette, hold_seconds: float = DEFAULT_HOLD, fade_seconds: float = DEFAULT_FADE) -> void:
		palette = shown
		hold = clampf(hold_seconds, 0.0, MAX_SECONDS)
		fade = clampf(fade_seconds, 0.0, MAX_SECONDS)

	func length() -> float:
		return hold + fade

	func clone() -> Stop:
		return Stop.new(palette, hold, fade)

	func equals(other: Stop) -> bool:
		return other != null and palette == other.palette and hold == other.hold and fade == other.fade


## What to show at one time: `from` mixed towards `to` by `factor` (0 = `from`).
class Sample:
	extends RefCounted
	var from: Palette
	var to: Palette
	var factor: float = 0.0

	func _init(first: Palette, second: Palette, amount: float) -> void:
		from = first
		to = second
		factor = clampf(amount, 0.0, 1.0)


## Off keeps the stops but shows the active palette alone.
var enabled: bool = false:
	set(value):
		if value != enabled:
			enabled = value
			changed.emit()

var _stops: Array[Stop] = []


func count() -> int:
	return _stops.size()


func is_full() -> bool:
	return _stops.size() >= MAX_STOPS


## A copy of a stop: change stops with set_stop().
func get_stop(at: int) -> Stop:
	return _stops[at].clone()


## Copies of the stops, in order.
func get_stops() -> Array[Stop]:
	var copies: Array[Stop] = []
	for stop: Stop in _stops:
		copies.append(stop.clone())
	return copies


## Whether the stop was added: refused when full or without a palette. `at` = -1 appends.
func add_stop(stop: Stop, at: int = -1) -> bool:
	if stop == null or stop.palette == null or is_full():
		return false
	_stops.insert(_stops.size() if at < 0 else mini(at, _stops.size()), stop.clone())
	changed.emit()
	return true


func remove_stop(at: int) -> bool:
	if at < 0 or at >= _stops.size():
		return false
	_stops.remove_at(at)
	changed.emit()
	return true


func move_stop(from: int, to: int) -> bool:
	if from < 0 or from >= _stops.size() or to < 0 or to >= _stops.size():
		return false
	if from != to:
		var stop: Stop = _stops[from]
		_stops.remove_at(from)
		_stops.insert(to, stop)
		changed.emit()
	return true


## Replaces one stop (palette, hold and fade).
func set_stop(at: int, stop: Stop) -> bool:
	if at < 0 or at >= _stops.size() or stop == null or stop.palette == null:
		return false
	if not stop.equals(_stops[at]):
		_stops[at] = stop.clone()
		changed.emit()
	return true


## Drops every stop showing `palette`; whether any was dropped.
func remove_palette(palette: Palette) -> bool:
	var kept: Array[Stop] = []
	for stop: Stop in _stops:
		if stop.palette != palette:
			kept.append(stop)
	if kept.size() == _stops.size():
		return false
	_stops = kept
	changed.emit()
	return true


## Takes the switch and stops of another blend (for undo).
func assign(other: PaletteBlend) -> void:
	if equals(other):
		return
	enabled = other.enabled
	_stops = other.get_stops()
	changed.emit()


## Seconds before the timeline repeats: every hold and fade added up.
func period() -> float:
	var total: float = 0.0
	for stop: Stop in _stops:
		total += stop.length()
	return total


## Whether the blend changes anything on screen: on, with at least one stop.
func is_shown() -> bool:
	return enabled and not _stops.is_empty()


## The palettes to mix at time `t` (looping), or null when not shown. One stop, or
## a timeline of no length, shows the first stop's palette.
func sample(t: float) -> Sample:
	if not is_shown():
		return null
	var total: float = period()
	if _stops.size() == 1 or total <= 0.0:
		return Sample.new(_stops[0].palette, _stops[0].palette, 0.0)
	var position: float = fposmod(maxf(0.0, t), total)
	for at: int in _stops.size():
		var stop: Stop = _stops[at]
		if position < stop.hold:
			return Sample.new(stop.palette, stop.palette, 0.0)
		position -= stop.hold
		if position < stop.fade:
			return Sample.new(stop.palette, _stops[(at + 1) % _stops.size()].palette, position / stop.fade)
		position -= stop.fade
	# Float error at the very end of the loop: that is the start again.
	return Sample.new(_stops[0].palette, _stops[0].palette, 0.0)


func clone() -> PaletteBlend:
	var copy: PaletteBlend = PaletteBlend.new()
	copy.enabled = enabled
	copy._stops = get_stops()
	return copy


func equals(other: PaletteBlend) -> bool:
	if other == null or other.enabled != enabled or other._stops.size() != _stops.size():
		return false
	for at: int in _stops.size():
		if not _stops[at].equals(other._stops[at]):
			return false
	return true


## The colours on screen for a sample: `from` mixed towards `to`, entry by entry,
## as the shader mixes them (entries past a palette's end are black, as on the GPU).
static func mixed_colors(shown: Sample, size: int) -> PackedColorArray:
	var colors: PackedColorArray = PackedColorArray()
	for index: int in size:
		var a: Color = shown.from.get_color(index) if index < shown.from.size() else Color.BLACK
		var b: Color = shown.to.get_color(index) if index < shown.to.size() else Color.BLACK
		colors.append(a.lerp(b, shown.factor))
	return colors
