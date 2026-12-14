class_name CycleClock
extends Node
## The document time `t` that colour cycling is drawn at. It plays (advancing with
## real time each frame), pauses, steps one frame and scrubs to any time. Views
## compute every offset from `t` alone (see CycleMath), never from the shader's
## TIME, so a paused or scrubbed frame is the frame playback shows at that time.
##
## `enabled` is the whole-document cycling switch (Tab): when off, every layer
## shows its own colours, whatever `t` is.

## The time moved (played, stepped or scrubbed).
signal time_changed(t: float)
signal playing_changed(playing: bool)
signal enabled_changed(enabled: bool)

## Seconds of document time; never negative. Setting it scrubs.
var time: float:
	get:
		return _time
	set(value):
		_set_time(value)
var playing: bool:
	get:
		return _playing
## The frame `t` falls in, at CycleMath.FRAME_RATE.
var frame: int:
	get:
		return floori(_time * CycleMath.FRAME_RATE + CycleMath.STEP_EPSILON)
var enabled: bool = true:
	set(value):
		if value != enabled:
			enabled = value
			enabled_changed.emit(enabled)

var _time: float = 0.0
var _playing: bool = false


func _init() -> void:
	name = "CycleClock"
	set_process(false)


func play() -> void:
	_set_playing(true)


func pause() -> void:
	_set_playing(false)


func toggle_playing() -> void:
	_set_playing(not _playing)


## Pauses and moves `count` frames on (back for negative counts), landing exactly
## on a frame.
func step_frame(count: int = 1) -> void:
	pause()
	_set_time(float(maxi(0, frame + count)) / CycleMath.FRAME_RATE)


## Pauses and goes back to time 0.
func rewind() -> void:
	pause()
	_set_time(0.0)


## Moves the time on by `seconds` while playing; does nothing when paused.
func advance(seconds: float) -> void:
	if _playing and seconds > 0.0:
		_set_time(_time + seconds)


func _process(delta: float) -> void:
	advance(delta)


func _set_playing(on: bool) -> void:
	if on != _playing:
		_playing = on
		set_process(on)
		playing_changed.emit(on)


func _set_time(value: float) -> void:
	var clamped: float = maxf(0.0, value)
	if clamped != _time:
		_time = clamped
		time_changed.emit(_time)
