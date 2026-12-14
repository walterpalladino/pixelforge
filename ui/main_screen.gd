class_name MainScreen
extends Control
## The editor's one window: a menu bar over the canvas area. Docks come in later
## milestones; the File menu has New, Open, Save and Save As.

## Smallest window the docks are laid out for, in screen pixels before UI scaling.
const MIN_WINDOW_SIZE: Vector2i = Vector2i(1280, 720)
## UI scale limits; the user's preference arrives with the preferences (M6-07).
const MIN_UI_SCALE: float = 1.0
const MAX_UI_SCALE: float = 2.0
const APP_NAME: String = "PixelForge"
const UNTITLED: String = "Untitled"
const FILE_FILTER: String = "*.pforge ; PixelForge Document"

enum FileItem { NEW, OPEN, SAVE, SAVE_AS }

var canvas_area: CanvasArea:
	get:
		return _canvas_area
var session: EditorSession:
	get:
		return _session

var _canvas_area: CanvasArea = CanvasArea.new()
var _session: EditorSession = EditorSession.new(Document.create(Document.DEFAULT_SIZE))
var _shown_document: Document = null
var _menu_bar: MenuBar = MenuBar.new()
var _file_menu: PopupMenu = PopupMenu.new()
var _new_dialog: NewDocumentDialog = NewDocumentDialog.new()
var _open_dialog: FileDialog = FileDialog.new()
var _save_dialog: FileDialog = FileDialog.new()
var _error_dialog: AcceptDialog = AcceptDialog.new()
var _discard_dialog: ConfirmationDialog = ConfirmationDialog.new()
## What to do once the user agrees to lose unsaved changes.
var _after_discard: Callable = Callable()


func _init() -> void:
	_build()
	_session.document_changed.connect(_on_document_changed)
	_on_document_changed()


func _ready() -> void:
	var window: Window = get_window()
	window.min_size = MIN_WINDOW_SIZE
	window.content_scale_factor = ui_scale_for(DisplayServer.screen_get_scale(window.current_screen))
	_update_title()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and handle_key(key):
		get_viewport().set_input_as_handled()


## Runs the shortcut for a key press. Whether the key was used.
func handle_key(key: InputEventKey) -> bool:
	var action: StringName = Shortcuts.action_for(key)
	match action:
		Shortcuts.UNDO:
			_session.undo()
		Shortcuts.REDO:
			_session.redo()
		Shortcuts.CANCEL:
			_session.tools.cancel()
		Shortcuts.NEW:
			run_file_item(FileItem.NEW)
		Shortcuts.OPEN:
			run_file_item(FileItem.OPEN)
		Shortcuts.SAVE:
			run_file_item(FileItem.SAVE)
		Shortcuts.SAVE_AS:
			run_file_item(FileItem.SAVE_AS)
		_:
			return Shortcuts.is_plain(key) and _session.tools.select_by_key(key.keycode)
	return true


func run_file_item(item: FileItem) -> void:
	match item:
		FileItem.NEW:
			_confirm_discard(_new_dialog.popup_centered)
		FileItem.OPEN:
			_confirm_discard(_open_dialog.popup_centered_ratio.bind(0.6))
		FileItem.SAVE:
			if _session.document.file_path.is_empty():
				run_file_item(FileItem.SAVE_AS)
			else:
				save_to(_session.document.file_path)
		FileItem.SAVE_AS:
			var path: String = _session.document.file_path
			_save_dialog.current_path = path if not path.is_empty() else UNTITLED + "." + DocumentFile.EXTENSION
			_save_dialog.popup_centered_ratio(0.6)


## Opens a file, reporting any problem. Returns it, or an empty string.
func open_path(path: String) -> String:
	var problem: String = _session.open(path)
	_report(problem)
	return problem


## Saves to a file (adding the .pforge extension if missing), reporting any
## problem. Returns it, or an empty string.
func save_to(path: String) -> String:
	var full: String = with_extension(path)
	var problem: String = _session.save(full)
	_report(problem)
	_update_title()
	return problem


## The window title: the file name, with * while there are unsaved changes.
func window_title() -> String:
	var document: Document = _session.document
	var file: String = document.file_path.get_file() if not document.file_path.is_empty() else UNTITLED
	return "%s%s — %s" % [file, "*" if document.dirty else "", APP_NAME]


static func with_extension(path: String) -> String:
	var extension: String = "." + DocumentFile.EXTENSION
	return path if path.to_lower().ends_with(extension) else path + extension


## The UI scale for a screen's scale factor (2.0 on a Retina display), kept within
## what the UI supports.
static func ui_scale_for(screen_scale: float) -> float:
	return clampf(screen_scale, MIN_UI_SCALE, MAX_UI_SCALE)


## Left paints with the primary index, right with the secondary.
static func ink_for(button: MouseButton) -> Tool.Ink:
	return Tool.Ink.SECONDARY if button == MOUSE_BUTTON_RIGHT else Tool.Ink.PRIMARY


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)

	_menu_bar.prefer_global_menu = false
	_file_menu.name = "File"
	_file_menu.add_item("New…", FileItem.NEW)
	_file_menu.add_item("Open…", FileItem.OPEN)
	_file_menu.add_separator()
	_file_menu.add_item("Save", FileItem.SAVE)
	_file_menu.add_item("Save As…", FileItem.SAVE_AS)
	_file_menu.id_pressed.connect(_on_file_menu_id)
	_menu_bar.add_child(_file_menu)
	column.add_child(_menu_bar)

	_canvas_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_canvas_area)
	_canvas_area.pointer_pressed.connect(_on_pointer_pressed)
	_canvas_area.pointer_dragged.connect(_session.drag)
	_canvas_area.pointer_released.connect(_on_pointer_released)

	_new_dialog.create_requested.connect(_session.new_document)
	add_child(_new_dialog)
	for dialog: FileDialog in [_open_dialog, _save_dialog]:
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.filters = PackedStringArray([FILE_FILTER])
		dialog.use_native_dialog = true
		add_child(dialog)
	_open_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_open_dialog.title = "Open Document"
	_open_dialog.file_selected.connect(open_path)
	_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.title = "Save Document"
	_save_dialog.file_selected.connect(save_to)
	_error_dialog.title = APP_NAME
	add_child(_error_dialog)
	_discard_dialog.title = "Unsaved Changes"
	_discard_dialog.dialog_text = "The document has unsaved changes. Discard them?"
	_discard_dialog.ok_button_text = "Discard"
	_discard_dialog.confirmed.connect(_on_discard_confirmed)
	_discard_dialog.canceled.connect(func() -> void: _after_discard = Callable())
	add_child(_discard_dialog)


## Runs `then` now, or after the user agrees to lose unsaved changes.
func _confirm_discard(then: Callable) -> void:
	if not _session.document.dirty:
		then.call()
		return
	_after_discard = then
	_discard_dialog.popup_centered()


func _on_discard_confirmed() -> void:
	var then: Callable = _after_discard
	_after_discard = Callable()
	if then.is_valid():
		then.call()


func _report(problem: String) -> void:
	if not problem.is_empty() and is_inside_tree():
		_error_dialog.dialog_text = problem
		_error_dialog.popup_centered()


func _on_file_menu_id(id: int) -> void:
	run_file_item(id as FileItem)


func _on_document_changed() -> void:
	if _shown_document != null:
		_shown_document.dirty_changed.disconnect(_on_dirty_changed)
	_shown_document = _session.document
	_shown_document.dirty_changed.connect(_on_dirty_changed)
	_canvas_area.set_document(_shown_document)
	_update_title()


func _on_dirty_changed(_dirty: bool) -> void:
	_update_title()


func _update_title() -> void:
	if is_inside_tree():
		get_window().title = window_title()


func _on_pointer_pressed(pixel: Vector2i, button: MouseButton) -> void:
	_session.press(pixel, ink_for(button))


func _on_pointer_released(pixel: Vector2i, button: MouseButton) -> void:
	_session.release(pixel, ink_for(button))
