class_name WorkDialog
extends Window
## A small window that says what is being done while a slow job runs on a worker
## thread (converting to a target, importing a big picture), so the app keeps
## drawing and does not look hung: a message, a moving bar and the seconds gone.
## It is exclusive, so the rest of the app takes no input until the job is done,
## and it cannot be closed meanwhile. A plain window with the dialogs' panel: an
## AcceptDialog keeps room for its buttons even when they are hidden.
##
## The job must not touch the document or the scene: it works on its own copies
## (see TargetConversion). `done` then runs on the main thread.
## When not `threaded` (headless runs: tests and tools) or not in the tree, the
## job and `done` run at once, in order, on the calling thread.

signal finished

## Whether jobs run on a worker thread.
static var threaded: bool = DisplayServer.get_name() != "headless"

var _panel: PanelContainer = PanelContainer.new()
var _message: Label = Label.new()
var _bar: ProgressBar = ProgressBar.new()
var _time: Label = Label.new()
var _thread: Thread = null
var _done: Callable = Callable()
var _started: int = 0


func _init() -> void:
	title = "Working"
	exclusive = true
	transient = true
	unresizable = true
	wrap_controls = true
	visible = false
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_message.name = "Message"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(280.0, 0.0)
	column.add_child(_message)
	_bar.name = "Bar"
	_bar.indeterminate = true
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(280.0, 12.0)
	column.add_child(_bar)
	_time.name = "Time"
	column.add_child(_time)
	visibility_changed.connect(_keep_shown)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_panel.add_theme_stylebox_override(&"panel", get_theme_stylebox(&"panel", &"AcceptDialog"))


## Runs `job` (no arguments) on a worker thread, showing `message`, then `done`
## (no arguments) on the main thread. One job at a time: false when one runs.
func run(message: String, job: Callable, done: Callable) -> bool:
	if is_working():
		return false
	if not threaded or not is_inside_tree():
		job.call()
		done.call()
		finished.emit()
		return true
	_message.text = message
	_time.text = "0 s"
	_done = done
	_started = Time.get_ticks_msec()
	_thread = Thread.new()
	_thread.start(job)
	# Next frame: the dialog that asked for the job may still be closing, and only
	# one exclusive window can show at a time.
	reset_size()
	popup_centered.call_deferred()
	set_process(true)
	return true


func is_working() -> bool:
	return _thread != null


func message() -> String:
	return _message.text


func _process(_delta: float) -> void:
	if _thread == null:
		set_process(false)
		return
	_time.text = "%d s" % ((Time.get_ticks_msec() - _started) / 1000)
	if _thread.is_alive():
		return
	_thread.wait_to_finish()
	_thread = null
	set_process(false)
	hide()
	var done: Callable = _done
	_done = Callable()
	done.call()
	finished.emit()


## Hidden while the job runs (its title bar's close button only asks), it comes
## back.
func _keep_shown() -> void:
	if not visible and is_working():
		popup_centered.call_deferred()


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
