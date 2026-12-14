class_name CycleRange
extends RefCounted
## A run of palette indices whose colours rotate during playback (colour cycling).
## Pixel data never changes: the shader shows each index with the colour of
## another slot in the run. Emits `changed` after every edit.

signal changed

enum Direction { FORWARD, REVERSE, PING_PONG }
## STEP moves one colour slot per step; SMOOTH blends between steps, on screen only.
enum Mode { STEP, SMOOTH }

const MAX_INDEX: int = 255
## Steps per second.
const MIN_SPEED: float = 0.1
const MAX_SPEED: float = 60.0
const DEFAULT_SPEED: float = 10.0

## First index in the range. Moving it past the end moves the end along.
var start_index: int:
	get:
		return _start
	set(value):
		set_bounds(value, maxi(value, _end))
## Last index, inclusive; never below the start.
var end_index: int:
	get:
		return _end
	set(value):
		set_bounds(_start, value)
## Steps per second; one step moves every colour one slot.
var speed: float = DEFAULT_SPEED:
	set(value):
		var clamped: float = clampf(value, MIN_SPEED, MAX_SPEED)
		if clamped != speed:
			speed = clamped
			changed.emit()
var direction: Direction = Direction.FORWARD:
	set(value):
		if value != direction:
			direction = value
			changed.emit()
var mode: Mode = Mode.STEP:
	set(value):
		if value != mode:
			mode = value
			changed.emit()
## Off keeps the range without animating it.
var active: bool = true:
	set(value):
		if value != active:
			active = value
			changed.emit()

var _start: int = 0
var _end: int = 0


static func create(start: int, end: int, steps_per_second: float = DEFAULT_SPEED,
		towards: Direction = Direction.FORWARD, how: Mode = Mode.STEP) -> CycleRange:
	var made: CycleRange = CycleRange.new()
	made.set_bounds(start, end)
	made.speed = steps_per_second
	made.direction = towards
	made.mode = how
	return made


## Sets both ends at once, so their order does not matter. The start is clamped to
## 0–255 and the end to start–255.
func set_bounds(start: int, end: int) -> void:
	var new_start: int = clampi(start, 0, MAX_INDEX)
	var new_end: int = clampi(end, new_start, MAX_INDEX)
	if new_start != _start or new_end != _end:
		_start = new_start
		_end = new_end
		changed.emit()


## How many indices the range covers.
func length() -> int:
	return _end - _start + 1


func contains(index: int) -> bool:
	return index >= _start and index <= _end


func overlaps(other: CycleRange) -> bool:
	return _start <= other._end and other._start <= _end


func clone() -> CycleRange:
	var copy: CycleRange = CycleRange.create(_start, _end, speed, direction, mode)
	copy.active = active
	return copy


func equals(other: CycleRange) -> bool:
	return other != null and _start == other._start and _end == other._end and speed == other.speed \
		and direction == other.direction and mode == other.mode and active == other.active
