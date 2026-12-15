class_name CycleMath
extends RefCounted
## The maths of colour cycling, shared by the canvas shader's uniforms and the CPU
## export compositor, so both show the same frame for the same document time `t`.
##
## A range of `len` indices moves one slot per step and takes `t * speed` steps by
## time `t`. Forward moves colours up the range, Reverse down, Ping-pong up and back
## (a period of 2(len − 1) steps). A pixel with index `i` in [start, end] shows the
## colour of slot start + (i − start + offset) mod len; where ranges overlap, the
## first active one wins.

## Frames per second for frame stepping, loop lengths and exports.
const FRAME_RATE: int = 60
## Exports hold at most this many frames; longer loops are cut with a warning.
const MAX_LOOP_FRAMES: int = 600
## Absorbs float error at exact step boundaries (0.3 s × 10 steps/s is 2.9999…).
const STEP_EPSILON: float = 0.000001
## A whole blend weight: blends mix colours with a weight from 0 (the first colour)
## to WEIGHT_ONE (the second), in whole numbers, on the GPU and the CPU alike.
const WEIGHT_ONE: int = 256


## The uniforms for one layer at one time: one entry per range, in order.
class Uniforms:
	extends RefCounted
	var starts: PackedInt32Array = PackedInt32Array()
	var ends: PackedInt32Array = PackedInt32Array()
	var offsets: PackedInt32Array = PackedInt32Array()
	var next_offsets: PackedInt32Array = PackedInt32Array()
	## 0 for Step ranges.
	var fractions: PackedFloat32Array = PackedFloat32Array()
	## The fractions as whole weights (see weight_of()): what the shader gets.
	var weights: PackedInt32Array = PackedInt32Array()

	func count() -> int:
		return starts.size()


## A loop length in frames, as exports need it.
class LoopLength:
	extends RefCounted
	var frames: int = 1
	## The true loop was longer than MAX_LOOP_FRAMES.
	var capped: bool = false
	## Some range's loop is not a whole number of frames, so `frames` is rounded.
	var rounded: bool = false

	## What to tell the user, or an empty string.
	func warning() -> String:
		if capped:
			return "The cycling loop is longer than %d frames; the export stops there." % MAX_LOOP_FRAMES
		if rounded:
			return "A cycle range or the palette blend does not loop on a whole frame; the loop is rounded."
		return ""


## Steps taken by time `t` (never negative).
static func steps_at(cycle: CycleRange, t: float) -> int:
	return maxi(0, floori(t * cycle.speed + STEP_EPSILON))


## The range's offset at time `t` (0 to len − 1), exactly as the GDD gives it.
static func compute_offset(cycle: CycleRange, t: float) -> int:
	return offset_at_step(cycle, steps_at(cycle, t))


## The offset after `steps` steps.
static func offset_at_step(cycle: CycleRange, steps: int) -> int:
	var count: int = cycle.length()
	if count <= 1 or cycle.speed <= 0.0:
		return 0
	match cycle.direction:
		CycleRange.Direction.FORWARD:
			return posmod(-steps, count)
		CycleRange.Direction.REVERSE:
			return posmod(steps, count)
		_:
			var period: int = 2 * (count - 1)
			var k: int = posmod(steps, period)
			var position: int = k if k < count else period - k
			return posmod(-position, count)


## The offset of the step after the one at time `t` (what Smooth blends towards).
static func next_offset(cycle: CycleRange, t: float) -> int:
	return offset_at_step(cycle, steps_at(cycle, t) + 1)


## How far through the current step time `t` is, for Smooth ranges; 0 for Step.
static func fraction(cycle: CycleRange, t: float) -> float:
	if cycle.mode != CycleRange.Mode.SMOOTH or cycle.length() <= 1:
		return 0.0
	var position: float = maxf(0.0, t * cycle.speed + STEP_EPSILON)
	return clampf(position - floorf(position), 0.0, 1.0)


## A blend fraction (0 to 1) as a whole weight from 0 to WEIGHT_ONE.
static func weight_of(amount: float) -> int:
	return clampi(roundi(amount * WEIGHT_ONE), 0, WEIGHT_ONE)


## Two 8-bit channel values mixed by a whole weight, rounded to the nearest: the
## formula the layer shader uses, so CPU and GPU agree to the last bit.
static func mix_channel(a: int, b: int, weight: int) -> int:
	return (a * (WEIGHT_ONE - weight) + b * weight + (WEIGHT_ONE >> 1)) >> 8


## Two colours mixed channel by channel with mix_channel(); opaque.
static func mix_colors(a: Color, b: Color, weight: int) -> Color:
	return Color8(mix_channel(a.r8, b.r8, weight), mix_channel(a.g8, b.g8, weight),
		mix_channel(a.b8, b.b8, weight))


## The uniforms for `ranges` (already resolved, see effective_ranges()) at `t`.
static func uniforms_at(ranges: Array[CycleRange], t: float) -> Uniforms:
	var result: Uniforms = Uniforms.new()
	for cycle: CycleRange in ranges.slice(0, CycleRangeSet.MAX_RANGES):
		result.starts.append(cycle.start_index)
		result.ends.append(cycle.end_index)
		result.offsets.append(compute_offset(cycle, t))
		result.next_offsets.append(next_offset(cycle, t))
		result.fractions.append(fraction(cycle, t))
		result.weights.append(weight_of(fraction(cycle, t)))
	return result


## The ranges that animate a layer: the document's set or the layer's own, only
## the active ones, in order. None for Reference layers, when the layer's switch
## is off, or when cycling is off for the whole document (`enabled`).
static func effective_ranges(document: Document, layer: Layer, enabled: bool = true) -> Array[CycleRange]:
	var none: Array[CycleRange] = []
	if not enabled or not layer.cycling_enabled or layer.kind == Layer.Kind.REFERENCE:
		return none
	var source: CycleRangeSet = document.cycle_ranges if layer.use_document_ranges else layer.cycle_ranges
	return source.get_active_ranges()


## The palette slot an index shows (Step: the current offsets only). Mirrors the
## shader: the first range holding the index wins.
static func shown_index(index: int, uniforms: Uniforms) -> int:
	for at: int in uniforms.count():
		var start: int = uniforms.starts[at]
		if index >= start and index <= uniforms.ends[at]:
			var length: int = uniforms.ends[at] - start + 1
			return start + (index - start + uniforms.offsets[at]) % length
	return index


## Positions (in the set) of active ranges that an earlier active range overlaps,
## so they lose there. The range editor flags them.
static func shadowed(ranges: CycleRangeSet) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	for at: int in ranges.count():
		if ranges.is_shadowed(at):
			found.append(at)
	return found


## Steps before the range looks the same again: len, or 2(len − 1) for Ping-pong;
## 0 when it never changes.
static func loop_steps(cycle: CycleRange) -> int:
	var count: int = cycle.length()
	if count <= 1:
		return 0
	return 2 * (count - 1) if cycle.direction == CycleRange.Direction.PING_PONG else count


## Seconds before the range repeats: len / speed (Ping-pong 2(len − 1) / speed).
static func loop_seconds(cycle: CycleRange) -> float:
	return loop_steps(cycle) / cycle.speed


## The document's loop: the least common multiple of every range in use and of
## the palette blend's period, if any (each rounded to whole frames), capped at
## MAX_LOOP_FRAMES.
static func loop_length(ranges: Array[CycleRange], blend_seconds: float = 0.0) -> LoopLength:
	var result: LoopLength = LoopLength.new()
	var periods: PackedFloat64Array = PackedFloat64Array()
	for cycle: CycleRange in ranges:
		if loop_steps(cycle) > 0:
			periods.append(loop_seconds(cycle))
	if blend_seconds > 0.0:
		periods.append(blend_seconds)
	var frames: int = 1
	for seconds: float in periods:
		var exact: float = seconds * FRAME_RATE
		var whole: int = maxi(1, roundi(exact))
		if absf(exact - whole) > 0.001:
			result.rounded = true
		frames = _lcm(frames, whole)
		if frames > MAX_LOOP_FRAMES:
			result.capped = true
			frames = MAX_LOOP_FRAMES
			break
	result.frames = frames
	return result


## Seconds before the palette blend repeats, or 0 when it is off or does not change.
static func blend_seconds(document: Document) -> float:
	var blend: PaletteBlend = document.palette_blend
	return blend.period() if blend.is_shown() and blend.count() > 1 else 0.0


## Every range in effect in the document: each visible Pixel and Text layer's effective ranges,
## without repeats (layers sharing the document set count it once).
static func ranges_in_use(document: Document) -> Array[CycleRange]:
	var found: Array[CycleRange] = []
	for layer: Layer in document.get_layers():
		if not layer.visible or layer.kind == Layer.Kind.REFERENCE:
			continue
		for cycle: CycleRange in effective_ranges(document, layer):
			if not found.has(cycle):
				found.append(cycle)
	return found


static func _lcm(a: int, b: int) -> int:
	@warning_ignore("integer_division")
	return a / _gcd(a, b) * b


static func _gcd(a: int, b: int) -> int:
	var x: int = a
	var y: int = b
	while y != 0:
		var rest: int = x % y
		x = y
		y = rest
	return x
