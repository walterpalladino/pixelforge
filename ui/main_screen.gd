class_name MainScreen
extends Control
## The editor's one window: a menu bar over the left dock (toolbox and tool
## options), the canvas area and the right dock (layers). Menus: File (New, Open,
## Save, Save As, Import, the exports), Edit (undo, clipboard, selection fill), Image (canvas
## operations), Layer (layer operations), Palette (the palette editor), Select
## (selection and floating selection) and View (aspect correction, grids, tile mode).
## Every menu item, tool and key command is an action (Actions), with keys the user
## can change in Edit > Preferences > Shortcuts.

## Quitting was agreed to (the window was closed, with nothing unsaved or the
## changes saved or discarded). The app then quits.
signal quit_approved

## Smallest window the docks are laid out for, in screen pixels before UI scaling.
const MIN_WINDOW_SIZE: Vector2i = Vector2i(1280, 720)
## UI scale limits; the user's preference arrives with the preferences (M6-07).
const MIN_UI_SCALE: float = 1.0
const MAX_UI_SCALE: float = 2.0
const APP_NAME: String = "PixelForge"
const UNTITLED: String = "Untitled"
const FILE_FILTER: String = "*.pforge ; PixelForge Document"
## Width of the left dock, in screen pixels before UI scaling.
const LEFT_DOCK_WIDTH: float = 210.0
const RIGHT_DOCK_WIDTH: float = 250.0
## Pictures a Reference layer can show.
const IMAGE_FILTER: String = "*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga ; Images"
const EXPORT_TITLES: Dictionary[FileItem, String] = {
	FileItem.EXPORT: "Export Picture", FileItem.EXPORT_RGBA: "Export Truecolour PNG",
	FileItem.EXPORT_LAYERS: "Export Layers as PNG", FileItem.EXPORT_ANIMATED_GIF: "Export Animated GIF",
	FileItem.EXPORT_SPRITE_STRIP: "Export Sprite Strip", FileItem.EXPORT_SPRITE_GRID: "Export Sprite Grid",
	FileItem.EXPORT_GODOT: "Export for Godot", FileItem.EXPORT_TARGET: "Export for Target",
}

enum FileItem { NEW, OPEN, SAVE, SAVE_AS, IMPORT, EXPORT, EXPORT_RGBA, EXPORT_LAYERS, EXPORT_ANIMATED_GIF,
	EXPORT_SPRITE_STRIP, EXPORT_SPRITE_GRID, EXPORT_GODOT, EXPORT_TARGET }
enum ImageItem { RESIZE, FLIP_HORIZONTAL, FLIP_VERTICAL, ROTATE_CLOCKWISE, ROTATE_COUNTERCLOCKWISE, CROP, STRICT, FIX_CLASHES, TARGET, SCALE, FLASH }
enum EditItem { UNDO, REDO, CUT, COPY, PASTE, DELETE, FILL, REPLACE_INDEX, PREFERENCES }
enum BrushItem { MAKE, FLIP_HORIZONTAL, FLIP_VERTICAL, ROTATE_CLOCKWISE, ROTATE_COUNTERCLOCKWISE, DOUBLE, HALVE,
	BUILTIN }
enum SelectItem { ALL, NONE, INVERT, FLIP_HORIZONTAL, FLIP_VERTICAL, ROTATE_CLOCKWISE, ROTATE_COUNTERCLOCKWISE,
	COMMIT, CANCEL }
enum ViewItem { ASPECT_CORRECTION, PIXEL_GRID, CELL_GRID, CLASHES, TILE_MODE, PREVIEW, ATTRIBUTES, ATTRIBUTE_KINDS }
enum HelpItem { MANUAL, SHORTCUTS, LICENSES, ABOUT }
enum PaletteItem { EDIT, RAMP, IMPORT, EXPORT, FROM_IMAGE, BLEND, BACKGROUND }
enum LayerItem { NEW, DUPLICATE, DELETE, RENAME, MOVE_UP, MOVE_DOWN, MERGE_DOWN, FLATTEN, REFERENCE, CONVERT_TEXT,
	IMPORT_PICTURE }

## The File menu's Open Recent item, and Clear Menu in it.
const RECENT_ITEM: int = 100
const CLEAR_RECENT_ITEM: int = 1000

## An action's item in a menu.
class MenuEntry:
	extends RefCounted
	var menu: PopupMenu
	var item: int
	var action: StringName


var canvas_area: CanvasArea:
	get:
		return _canvas_area
var session: EditorSession:
	get:
		return _session
var toolbox: Toolbox:
	get:
		return _toolbox
var tool_options: ToolOptionsPanel:
	get:
		return _tool_options
var layers_panel: LayersPanel:
	get:
		return _layers_panel
var palette_editor: PaletteEditor:
	get:
		return _palette_editor
var cycle_range_panel: CycleRangePanel:
	get:
		return _cycle_range_panel
var playback_bar: PlaybackBar:
	get:
		return _playback_bar
var blend_dialog: PaletteBlendDialog:
	get:
		return _blend_dialog
var ramp_editor: RampEditor:
	get:
		return _ramp_editor
## The cycling time for this window's document.
var clock: CycleClock:
	get:
		return _clock
var palette_strip: PaletteStrip:
	get:
		return _palette_strip
var from_image_dialog: PaletteFromImageDialog:
	get:
		return _from_image_dialog
## This run's autosave (M6-09).
var autosave: Autosave:
	get:
		return _autosave
## Every command, its keys (M6-05).
var actions: Actions:
	get:
		return _actions

var _canvas_area: CanvasArea = CanvasArea.new()
var _actions: Actions = Actions.new()
## The menu item of each action listed in a menu.
var _menu_entries: Array[MenuEntry] = []
## What greys out a menu's items, by menu.
var _menu_syncs: Dictionary[PopupMenu, Callable] = {}
## The group of a menu's actions when it is not the menu's name.
var _menu_groups: Dictionary[PopupMenu, String] = {}
var _session: EditorSession = EditorSession.new(Document.create(Document.DEFAULT_SIZE))
var _shown_document: Document = null
var _toolbox: Toolbox = Toolbox.new()
var _tool_options: ToolOptionsPanel = ToolOptionsPanel.new()
var _layers_panel: LayersPanel = LayersPanel.new()
var _layer_menu: PopupMenu = PopupMenu.new()
var _palette_menu: PopupMenu = PopupMenu.new()
var _builtin_menu: PopupMenu = PopupMenu.new()
var _palette_editor: PaletteEditor = PaletteEditor.new()
var _ramp_editor: RampEditor = RampEditor.new()
var _screen_permission_dialog: ScreenPermissionDialog = ScreenPermissionDialog.new()
var _blend_dialog: PaletteBlendDialog = PaletteBlendDialog.new()
var _cycle_range_panel: CycleRangePanel = CycleRangePanel.new()
var _playback_bar: PlaybackBar = PlaybackBar.new()
var _preview: PreviewPanel = PreviewPanel.new()
## Undo, redo and tile mode under the toolbox.
var _quick_actions: HBoxContainer = HBoxContainer.new()
var _shown_stack: UndoStack = null
var _status_bar: StatusBar = StatusBar.new()
var _help_menu: PopupMenu = PopupMenu.new()
var _about_dialog: AcceptDialog = AcceptDialog.new()
## View > Clash Overlay.
var _clashes_shown: bool = true
## View > Choose Attribute View: the view last chosen, shown by View > Attribute
## View when the target has it.
var _attribute_choice: StringName = &""
var _attribute_menu: PopupMenu = PopupMenu.new()
## Image > Target: None, then a submenu of screens per platform.
var _target_menu: PopupMenu = PopupMenu.new()
var _manual_window: ManualWindow = null
var _licenses_dialog: LicensesDialog = null
var _shortcuts_window: ShortcutsWindow = ShortcutsWindow.new()
var _from_image_dialog: PaletteFromImageDialog = PaletteFromImageDialog.new()
var _truecolor_dialog: TruecolorImportDialog = TruecolorImportDialog.new()
var _layer_picture_dialog: FileDialog = FileDialog.new()
var _palette_strip: PaletteStrip = PaletteStrip.new()
var _clock: CycleClock = CycleClock.new()
var _palette_import_dialog: FileDialog = FileDialog.new()
var _palette_export_dialog: FileDialog = FileDialog.new()
var _palette_image_dialog: FileDialog = FileDialog.new()
var _reference_dialog: FileDialog = FileDialog.new()
var _menu_bar: MenuBar = MenuBar.new()
var _file_menu: PopupMenu = PopupMenu.new()
var _new_dialog: NewDocumentDialog = NewDocumentDialog.new()
var _open_dialog: FileDialog = FileDialog.new()
var _save_dialog: FileDialog = FileDialog.new()
var _import_dialog: FileDialog = FileDialog.new()
var _export_dialog: FileDialog = FileDialog.new()
## Which export the export dialog is for.
var _export_kind: FileItem = FileItem.EXPORT
## The export dialog's "Format" option for a target whose formats share an
## extension (M7-27): its label.
const FORMAT_OPTION: String = "Format"
## Asks whether to import every frame of an animated GIF.
var _frames_dialog: ConfirmationDialog = ConfirmationDialog.new()
var _pending_import: String = ""
## Asks what to do when an ILBM cannot keep the document's cycling.
var _ilbm_dialog: ConfirmationDialog = ConfirmationDialog.new()
## Asks for the fill index and the palette when an indexed export needs them.
var _choices_dialog: ExportChoicesDialog = ExportChoicesDialog.new()
## The indexed export waiting for the dialogs above.
var _pending_export: String = ""
var _pending_animated: bool = false
var _pending_cycling: bool = true
var _pending_time: float = 0.0
## The name exports start from: the imported picture's, else the document's.
var _export_name: String = ""
var _error_dialog: AcceptDialog = AcceptDialog.new()
var _preferences_dialog: PreferencesDialog = PreferencesDialog.new()
var _discard_dialog: ConfirmationDialog = ConfirmationDialog.new()
var _image_menu: PopupMenu = PopupMenu.new()
var _edit_menu: PopupMenu = PopupMenu.new()
var _select_menu: PopupMenu = PopupMenu.new()
var _brush_menu: PopupMenu = PopupMenu.new()
var _font_dialog: FileDialog = FileDialog.new()
var _font_cell_dialog: CellSizeDialog = CellSizeDialog.new()
## The image-grid font waiting for its cell size.
var _pending_font: String = ""
## The licence note shows once per run, when the first font is embedded (D-05).
static var _font_note_shown: bool = false
var _view_menu: PopupMenu = PopupMenu.new()
var _resize_dialog: ResizeCanvasDialog = ResizeCanvasDialog.new()
var _scale_dialog: ScaleImageDialog = ScaleImageDialog.new()
var _convert_dialog: ConvertTargetDialog = ConvertTargetDialog.new()
## Says what is being done while a slow job runs on a worker thread.
var _work_dialog: WorkDialog = WorkDialog.new()
## The target the convert dialog is about: profile, mode and screen ids.
var _converting: PackedStringArray = PackedStringArray()
## What to do once the user agrees to lose unsaved changes.
var _after_discard: Callable = Callable()
## What to do once Save As has saved (after "Save" in the unsaved-changes question).
var _after_save: Callable = Callable()
## Whether this is the app itself, not a test: only the app reads and writes the
## user's files, autosaves on a timer and quits.
var _is_app: bool = false
var _autosave: Autosave = Autosave.new()
var _autosave_timer: Timer = Timer.new()
## Edits since the last autosave.
var _autosave_pending: bool = false
var _recovery_dialog: RecoveryDialog = RecoveryDialog.new()
var _recent_menu: PopupMenu = PopupMenu.new()
## The picture the truecolour import dialog is showing, for Open Recent.
var _truecolor_path: String = ""


func _init() -> void:
	_build()
	_session.document_changed.connect(_on_document_changed)
	_on_document_changed()


func _ready() -> void:
	var window: Window = get_window()
	window.min_size = MIN_WINDOW_SIZE
	# Dialogs, menus and pickers' popups are windows of their own, and a window
	# smooths textures unless told otherwise: the project's nearest filter reaches
	# only the main window. Smoothed, the theme's raised boxes (M3-L6) blur into
	# gradients and pixel icons go soft.
	_sharpen_windows(self)
	get_tree().node_added.connect(_sharpen_window)
	# Only the app itself reads the user's preferences; tests keep the defaults.
	if get_tree().current_scene == self:
		_is_app = true
		AppSettings.load_file()
		_actions.load_file(AppSettings.folder)
		RecentFiles.keep = true
		RecentFiles.load_file()
		# Closing the window asks first when there are unsaved changes.
		get_tree().set_auto_accept_quit(false)
		# A document given on the command line (how the desktop opens one).
		var given: String = document_argument(OS.get_cmdline_args() + OS.get_cmdline_user_args())
		if not given.is_empty():
			open_path.call_deferred(given)
		offer_recovery.call_deferred()
	apply_settings()
	_update_title()


## Gives every window under `node` the main window's nearest texture filter.
func _sharpen_windows(node: Node) -> void:
	_sharpen_window(node)
	for child: Node in node.get_children(true):
		_sharpen_windows(child)


func _sharpen_window(node: Node) -> void:
	var window: Window = node as Window
	if window != null:
		window.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST


## Puts AppSettings into effect.
func apply_settings() -> void:
	theme = AppTheme.named(AppSettings.theme, AppSettings.pixel_font)
	_session.undo_budget = AppSettings.undo_budget_mb * AppSettings.MEGABYTE
	_restart_autosave_timer()
	if is_inside_tree():
		var window: Window = get_window()
		window.content_scale_factor = ui_scale_setting(AppSettings.ui_scale,
			DisplayServer.screen_get_scale(window.current_screen))
	_canvas_area.pan_speed = AppSettings.pan_speed
	_canvas_area.grid.pixel_color = AppSettings.pixel_grid_color
	_canvas_area.grid.cell_size = AppSettings.cell_size
	_canvas_area.grid.cell_color = AppSettings.cell_color


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_quit()


## Closing the window (or Cmd+Q): asks first when there are unsaved changes.
func request_quit() -> void:
	_confirm_discard(_finish_quit)


func _finish_quit() -> void:
	# Nothing is left to recover.
	_autosave.remove()
	quit_approved.emit()
	if _is_app:
		get_tree().quit()


# Autosave and recovery (M6-09, M6-10) --------------------------------------------

func _restart_autosave_timer() -> void:
	var seconds: float = AppSettings.autosave_minutes * 60.0
	if not _is_app or seconds <= 0.0:
		_autosave_timer.stop()
	elif _autosave_timer.is_stopped() or _autosave_timer.wait_time != seconds:
		_autosave_timer.start(seconds)


## Writes the autosave if the document changed since the last one; an unchanged
## (saved) document needs none, and loses any it had. A stroke under way waits
## for the next time. Returns what went wrong, or "".
func autosave_now() -> String:
	if not _session.document.dirty:
		_autosave.remove()
		_autosave_pending = false
		return ""
	if not _autosave_pending or _session.tools.is_busy():
		return ""
	var problem: String = _autosave.write(_session.document, document_name())
	if problem.is_empty():
		_autosave_pending = false
	return problem


func _on_autosave_timer() -> void:
	var problem: String = autosave_now()
	if not problem.is_empty():
		push_warning("Autosave: " + problem)


func _on_edited() -> void:
	_autosave_pending = true


## Offers the autosaves a crash left behind, if any.
func offer_recovery() -> void:
	var entries: Array[Autosave.Entry] = Autosave.leftovers(_autosave.id)
	if entries.is_empty():
		return
	_recovery_dialog.prepare(entries)
	if is_inside_tree():
		_recovery_dialog.popup_centered()


## Opens an autosave as this run's unsaved document, autosaved again at once as
## this run's, and removes the old one. Returns the problem reported, or "".
func recover(entry: Autosave.Entry) -> String:
	var result: LoadResult = Autosave.restore(entry)
	if not result.is_ok():
		_report(result.error)
		return result.error
	_session.recover(result.document)
	var warnings: PackedStringArray = result.warnings.duplicate()
	warnings.append_array(_session.open_warnings)
	_report("\n\n".join(warnings))
	var problem: String = autosave_now()
	if problem.is_empty():
		Autosave.discard_files(entry.id)
	_report(problem)
	return problem


# Recent files (M6-11) ------------------------------------------------------------

func _fill_recent_menu() -> void:
	_recent_menu.clear()
	var paths: PackedStringArray = RecentFiles.paths()
	if paths.is_empty():
		_recent_menu.add_item("No Recent Files", 0)
		_recent_menu.set_item_disabled(0, true)
		return
	for at: int in paths.size():
		_recent_menu.add_item(RecentFiles.label_for(paths[at]), at)
		_recent_menu.set_item_tooltip(at, paths[at])
	_recent_menu.add_separator()
	_recent_menu.add_item("Clear Menu", CLEAR_RECENT_ITEM)


func _on_recent_id(id: int) -> void:
	if id == CLEAR_RECENT_ITEM:
		RecentFiles.clear()
		return
	var paths: PackedStringArray = RecentFiles.paths()
	if id >= 0 and id < paths.size():
		open_recent(paths[id])


## Opens a recent document, or imports a recent picture, after asking about
## unsaved changes. A file that is gone leaves the list. Returns the problem
## reported, or "".
func open_recent(path: String) -> String:
	if not FileAccess.file_exists(path):
		RecentFiles.remove(path)
		var problem: String = "%s is no longer there." % path.get_file()
		_report(problem)
		return problem
	_confirm_discard(_open_any.bind(path))
	return ""


func _open_any(path: String) -> void:
	if path.get_extension().to_lower() == DocumentFile.EXTENSION:
		open_path(path)
	else:
		import_from(path)


## Tab would move the keyboard focus before _unhandled_key_input saw it: take it
## here for its action (Colour Cycling by default), unless text is being typed.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	# In text fields and dialogs keys keep their usual jobs (Tab moves the focus).
	if key == null or not _keys_reach_canvas():
		return
	# Typed text comes before every shortcut and tool key.
	if _session.is_editing_text() and handle_text_key(key):
		get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_TAB and handle_key(key):
		get_viewport().set_input_as_handled()


## Whether keys are for the canvas: not typed into a field or a dialog.
func _keys_reach_canvas() -> bool:
	if not is_inside_tree():
		return true
	var focused: Control = get_viewport().gui_get_focus_owner()
	return not (focused is LineEdit or focused is TextEdit or (focused != null and focused.get_window() != get_window()))


## A key while text is typed: characters, Enter (commit), Shift+Enter (new line),
## Esc (cancel), Backspace, Delete, Left, Right, Home, End. Whether it was used;
## Ctrl/Cmd shortcuts pass on (and end the typing like any other operation).
func handle_text_key(key: InputEventKey) -> bool:
	if key.is_command_or_control_pressed() or key.keycode == KEY_TAB:
		return false
	if not key.pressed:
		return true
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if key.shift_pressed:
				_session.type_text("\n")
			else:
				_report(_session.commit_text())
		KEY_ESCAPE:
			_session.cancel_text()
		KEY_BACKSPACE:
			_session.erase_text(true)
		KEY_DELETE:
			_session.erase_text(false)
		KEY_LEFT:
			_session.move_text_caret(-1)
		KEY_RIGHT:
			_session.move_text_caret(1)
		KEY_HOME:
			_session.move_text_caret_to_line_edge(false)
		KEY_END:
			_session.move_text_caret_to_line_edge(true)
		_:
			if key.unicode >= 32:
				_session.type_text(String.chr(key.unicode))
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and handle_key(key):
		get_viewport().set_input_as_handled()


## Runs the action for a key press. Whether the key was used: not when no action
## has it, or its action cannot run now (as its menu item would be greyed out).
func handle_key(key: InputEventKey) -> bool:
	var action: Actions.Action = _actions.for_key(key)
	if action == null or not action.is_enabled():
		return false
	action.run.call()
	return true


## Escape: abandons the stroke under way, else the floating pixels.
func cancel() -> void:
	if _session.tools.is_busy():
		_session.tools.cancel()
	else:
		_session.cancel_float()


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
		FileItem.IMPORT:
			_confirm_discard(_import_dialog.popup_centered_ratio.bind(0.6))
		_:
			_export_kind = item
			_export_dialog.title = EXPORT_TITLES[item]
			_export_dialog.filters = export_filters(item) if item != FileItem.EXPORT_TARGET else target_filters()
			_export_dialog.current_file = export_base_name() + (export_extension(item)
				if item != FileItem.EXPORT_TARGET else "." + _session.target_formats()[0].extension)
			set_up_format_option(item)
			_export_dialog.popup_centered_ratio(0.6)


## The file name exports start from, without extension.
func export_base_name() -> String:
	if not _export_name.is_empty():
		return _export_name
	var path: String = _session.document.file_path
	return path.get_file().get_basename() if not path.is_empty() else UNTITLED


static func export_extension(item: FileItem) -> String:
	match item:
		FileItem.EXPORT_ANIMATED_GIF:
			return ".gif"
		FileItem.EXPORT_GODOT:
			return ".tscn"
	return ".png"


static func export_filters(item: FileItem) -> PackedStringArray:
	match item:
		FileItem.EXPORT:
			return PictureFile.EXPORT_FILTERS
		FileItem.EXPORT_ANIMATED_GIF:
			return PackedStringArray(["*.gif ; GIF"])
		FileItem.EXPORT_GODOT:
			return PackedStringArray(["*.tscn ; Godot Scene"])
	return PackedStringArray(["*.png ; PNG"])


## The file dialog filters of the target's own formats (M7-09).
func target_filters() -> PackedStringArray:
	var filters: PackedStringArray = PackedStringArray()
	for format: TargetExporter in _session.target_formats():
		filters.append(format.filter())
	return filters


## Gives the export dialog a "Format" option listing the target's formats when two
## share an extension (PC VGA's two Deluxe Paint .lbm), and no option otherwise.
func set_up_format_option(item: FileItem) -> void:
	_export_dialog.option_count = 0
	if item != FileItem.EXPORT_TARGET or not _session.target_formats_share_extension():
		return
	var names: PackedStringArray = PackedStringArray()
	for format: TargetExporter in _session.target_formats():
		names.append("%s (.%s)" % [format.name, format.extension])
	_export_dialog.add_option(FORMAT_OPTION, names, 0)


## The id of the format chosen in the export dialog's "Format" option, or empty
## when it has none.
func chosen_target_format() -> StringName:
	if _export_dialog.option_count == 0:
		return &""
	var formats: Array[TargetExporter] = _session.target_formats()
	var chosen: Dictionary = _export_dialog.get_selected_options()
	var at: int = chosen[FORMAT_OPTION] if chosen.get(FORMAT_OPTION) is int else 0
	return formats[at].id if at >= 0 and at < formats.size() else &""


## File > Export for Target needs a target with a format of its own.
func _sync_file_menu() -> void:
	_file_menu.set_item_disabled(_file_menu.get_item_index(FileItem.EXPORT_TARGET), _session.target_formats().is_empty())


## Imports a picture as a new document; an animated GIF first asks whether to
## take all its frames. Returns the problem reported, or "".
func import_from(path: String) -> String:
	var frames: int = PictureFile.frame_count(path)
	if frames > 1 and is_inside_tree():
		_pending_import = path
		_frames_dialog.dialog_text = "This GIF has %d frames. Import every frame (each becomes a layer), " % frames \
			+ "or only the first?"
		_frames_dialog.popup_centered()
		return ""
	var contents: PictureContents = PictureFile.read(path)
	if contents.is_ok() and contents.truecolor != null:
		_truecolor_path = path
		return open_truecolor(contents.truecolor, path.get_file().get_basename(), PictureImport.Target.DOCUMENT)
	return finish_import(path, false)


## Reads any picture and shows the truecolour import dialog for it, set to make a
## new layer (indexed pictures are taken in their colours). Returns the problem
## reported, or "".
func import_layer_from(path: String) -> String:
	var contents: PictureContents = PictureFile.read(path)
	if not contents.is_ok():
		_report(contents.error)
		return contents.error
	var picture: Image = contents.truecolor if contents.truecolor != null else contents.frames[0].to_rgba()
	return open_truecolor(picture, path.get_file().get_basename(), PictureImport.Target.LAYER)


## Shows the truecolour import dialog for a picture.
func open_truecolor(picture: Image, picture_title: String, target: PictureImport.Target) -> String:
	_truecolor_dialog.prepare(picture, picture_title, target)
	if is_inside_tree():
		_truecolor_dialog.popup_centered()
	return ""


## Places the picture as the truecolour import dialog shows it. Returns the
## problem reported, or "".
## The picture is mapped in full on a worker thread while the work dialog
## shows; the problem is known at once only when the job runs at once (headless).
func finish_truecolor_import() -> String:
	var placing: TruecolorImportDialog.Placing = _truecolor_dialog.begin_apply()
	if not placing.problem.is_empty():
		_report(placing.problem)
		return placing.problem
	if not _work_dialog.run("Importing the picture...", placing.compute, _truecolor_placed.bind(placing)):
		_report(EditorSession.PROBLEM_BUSY)
		return EditorSession.PROBLEM_BUSY
	return placing.problem


func _truecolor_placed(placing: TruecolorImportDialog.Placing) -> void:
	placing.problem = _truecolor_dialog.finish_apply(placing)
	if placing.problem.is_empty():
		if placing.target == PictureImport.Target.DOCUMENT:
			_export_name = placing.title
			if not _truecolor_path.is_empty():
				RecentFiles.add(_truecolor_path)
		_report("\n\n".join(_session.open_warnings))
	_report(placing.problem)


func finish_import(path: String, all_frames: bool) -> String:
	var problem: String = _session.import_picture(path, all_frames)
	if problem.is_empty():
		RecentFiles.add(path)
		_export_name = path.get_file().get_basename()
		_report("\n\n".join(_session.open_warnings))
	_report(problem)
	return problem


## Runs the export chosen in the File menu (`_export_kind`) to `path`, adding the
## extension when it is missing. An ILBM that cannot keep the cycling asks first,
## and indexed exports ask for the fill index and palette when they need them
## (see export_indexed()). Returns the problem reported, or "".
func export_to(path: String) -> String:
	# The file dialog emits before it closes; it must let go for the next dialog.
	if _export_dialog.visible:
		_export_dialog.hide()
	var t: float = _clock.time
	var problem: String = ""
	match _export_kind:
		FileItem.EXPORT:
			var full: String = path if PictureFile.format_for(path) >= 0 else path + ".png"
			var problems: PackedStringArray = _session.ilbm_problems()
			if PictureFile.format_for(full) == PictureFile.Format.ILBM and not problems.is_empty() and is_inside_tree():
				_pending_export = full
				_ilbm_dialog.dialog_text = "\n".join(problems) + "\n\nSave the picture as it shows now, without " \
					+ "cycling? An animated GIF can keep the cycling instead."
				_ilbm_dialog.popup_centered()
				return ""
			return export_indexed(full, false, true)
		FileItem.EXPORT_RGBA:
			problem = _session.export_rgba_png(_with(path, ".png"), t)
		FileItem.EXPORT_LAYERS:
			problem = _session.export_layer_pngs(_with(path, ".png"), t)
		FileItem.EXPORT_ANIMATED_GIF:
			return export_indexed(_with(path, ".gif"), true, true)
		FileItem.EXPORT_SPRITE_STRIP, FileItem.EXPORT_SPRITE_GRID:
			problem = _session.export_sprite_sheet(_with(path, ".png"), _export_kind == FileItem.EXPORT_SPRITE_GRID)
		FileItem.EXPORT_GODOT:
			problem = _session.export_godot(_with(path, ".tscn"))
		FileItem.EXPORT_TARGET:
			var formats: Array[TargetExporter] = _session.target_formats()
			var format_id: StringName = chosen_target_format()
			var known: bool = formats.any(func(format: TargetExporter) -> bool:
				return path.get_extension().to_lower() == format.extension)
			var chosen: TargetExporter = _session.target_format_for("", format_id)
			problem = _session.export_target(path if known or chosen == null else path + "." + chosen.extension,
				format_id)
	return _finish_export(problem)


## Saves the ILBM waiting in `_pending_export` without its cycling.
func export_without_cycling() -> String:
	return export_indexed(_pending_export, false, false)


## Exports the indexed picture (or the animated GIF when `animated`) to `path`,
## first asking for the fill index and the palette when the export needs them
## (only when shown on screen; otherwise it takes the defaults).
func export_indexed(path: String, animated: bool, cycling: bool) -> String:
	_pending_export = path
	_pending_animated = animated
	_pending_cycling = cycling
	_pending_time = _clock.time
	var format: PictureFile.Format = PictureFile.Format.GIF if animated \
		else PictureFile.format_for(path) as PictureFile.Format
	if _choices_dialog.prepare(_session, format) and is_inside_tree():
		_choices_dialog.popup_centered()
		return ""
	return run_pending_export(-1, PictureExport.BAKED)


## Runs the export waiting in `_pending_export` with these choices.
func run_pending_export(fill_index: int, palette: int) -> String:
	if _pending_animated:
		return _finish_export(_session.export_animated_gif(_pending_export, fill_index, palette))
	return _finish_export(_session.export_picture(_pending_export, _pending_time, _pending_cycling, fill_index,
		palette))


func _finish_export(problem: String) -> String:
	if problem.is_empty() and not _session.export_warnings.is_empty():
		_report("The file was saved. It could not keep everything:\n\n" + "\n\n".join(_session.export_warnings))
	_report(problem)
	return problem


static func _with(path: String, extension: String) -> String:
	return path if path.to_lower().ends_with(extension) else path + extension


func run_image_item(item: ImageItem) -> void:
	match item:
		ImageItem.RESIZE:
			_resize_dialog.prepare(_session.document.size)
			_resize_dialog.popup_centered()
		ImageItem.SCALE:
			_scale_dialog.prepare(_session.document.size)
			_scale_dialog.popup_centered()
		ImageItem.FLIP_HORIZONTAL:
			_session.flip_canvas(true)
		ImageItem.FLIP_VERTICAL:
			_session.flip_canvas(false)
		ImageItem.ROTATE_CLOCKWISE:
			_session.rotate_canvas(true)
		ImageItem.ROTATE_COUNTERCLOCKWISE:
			_session.rotate_canvas(false)
		ImageItem.CROP:
			_report(_session.crop_to_selection())
		ImageItem.STRICT:
			_session.strict = not _session.strict
		ImageItem.FIX_CLASHES:
			_report(_session.fix_clashes())
		ImageItem.FLASH:
			_report(_session.toggle_flash())


## Undo, redo, the clipboard and selection fills. Problems are reported.
func run_edit_item(item: EditItem) -> void:
	var document: Document = _session.document
	match item:
		EditItem.UNDO:
			_session.undo()
		EditItem.REDO:
			_session.redo()
		EditItem.CUT:
			var problem: String = _session.cut_selection()
			_report(problem)
			if problem.is_empty():
				SystemClipboard.put_image(_session.clipboard_image())
		EditItem.COPY:
			var problem: String = _session.copy_selection()
			_report(problem)
			if problem.is_empty():
				SystemClipboard.put_image(_session.clipboard_image())
		EditItem.PASTE:
			_report(_session.paste())
		EditItem.DELETE:
			_report(_session.delete_selection())
		EditItem.FILL:
			_report(_session.fill_selection(document.primary_index))
		EditItem.REPLACE_INDEX:
			_report(_session.replace_index(document.secondary_index, document.primary_index))
		EditItem.PREFERENCES:
			_preferences_dialog.prepare(_canvas_area.grid.cell_grid)
			_preferences_dialog.popup_centered()


## Making and changing the custom brush. Problems are reported.
func run_brush_item(item: BrushItem) -> void:
	match item:
		BrushItem.MAKE:
			_report(_session.make_brush())
		BrushItem.FLIP_HORIZONTAL:
			_report(_session.flip_brush(true))
		BrushItem.FLIP_VERTICAL:
			_report(_session.flip_brush(false))
		BrushItem.ROTATE_CLOCKWISE:
			_report(_session.rotate_brush(true))
		BrushItem.ROTATE_COUNTERCLOCKWISE:
			_report(_session.rotate_brush(false))
		BrushItem.DOUBLE:
			_report(_session.double_brush())
		BrushItem.HALVE:
			_report(_session.halve_brush())
		BrushItem.BUILTIN:
			_session.use_builtin_brush()


func run_select_item(item: SelectItem) -> void:
	match item:
		SelectItem.ALL:
			_report(_session.select_all())
		SelectItem.NONE:
			_report(_session.deselect())
		SelectItem.INVERT:
			_report(_session.invert_selection())
		SelectItem.FLIP_HORIZONTAL:
			_report(_session.flip_selection(true))
		SelectItem.FLIP_VERTICAL:
			_report(_session.flip_selection(false))
		SelectItem.ROTATE_CLOCKWISE:
			_report(_session.rotate_selection(true))
		SelectItem.ROTATE_COUNTERCLOCKWISE:
			_report(_session.rotate_selection(false))
		SelectItem.COMMIT:
			_session.commit_float()
		SelectItem.CANCEL:
			_session.cancel_float()


func run_layer_item(item: LayerItem) -> void:
	var at: int = _session.document.index_of(_session.get_active_layer())
	match item:
		LayerItem.NEW:
			_report(_session.add_layer())
		LayerItem.DUPLICATE:
			_report(_session.duplicate_layer())
		LayerItem.DELETE:
			_report(_session.delete_layer())
		LayerItem.RENAME:
			for row: LayerRow in _layers_panel.get_rows():
				if row.layer == _session.get_active_layer():
					row.begin_rename()
		LayerItem.MOVE_UP:
			_report(_session.move_layer(at, at + 1))
		LayerItem.MOVE_DOWN:
			_report(_session.move_layer(at, at - 1))
		LayerItem.MERGE_DOWN:
			_report(_session.merge_down())
		LayerItem.FLATTEN:
			_report(_session.flatten_visible())
		LayerItem.IMPORT_PICTURE:
			_layer_picture_dialog.popup_centered_ratio(0.6)
		LayerItem.REFERENCE:
			_reference_dialog.popup_centered_ratio(0.6)
		LayerItem.CONVERT_TEXT:
			_report(_session.convert_text_layer())


## Adds a Reference layer showing the picture at `path`, reporting any problem.
## Returns it, or an empty string.
func add_reference_from(path: String) -> String:
	var picture: Image = Image.load_from_file(path)
	var problem: String = _session.add_reference_layer(picture, path.get_file().get_basename())
	if picture == null:
		problem = "\"%s\" could not be read as a picture." % path.get_file()
	_report(problem)
	return problem


func run_view_item(item: ViewItem) -> void:
	var grid: GridOverlay = _canvas_area.grid
	match item:
		ViewItem.ASPECT_CORRECTION:
			_canvas_area.set_aspect_correction(not _canvas_area.is_aspect_correction())
		ViewItem.PIXEL_GRID:
			grid.pixel_grid = not grid.pixel_grid
		ViewItem.CELL_GRID:
			grid.cell_grid = not grid.cell_grid
		ViewItem.CLASHES:
			_clashes_shown = not _clashes_shown
			show_clashes()
		ViewItem.ATTRIBUTES:
			toggle_attributes()
		ViewItem.TILE_MODE:
			set_tile_mode(not _session.tile_mode)
		ViewItem.PREVIEW:
			_preview.visible = not _preview.visible
			(find_child("PreviewLine", true, false) as Control).visible = _preview.visible
	_sync_view_menu()


## Outlines the places that break the document's target (M7-02), when the
## overlay is on and the document has a target PixelForge knows.
func show_clashes() -> void:
	var tracker: ClashTracker = _session.clashes
	var rects: Array[Rect2i] = []
	if _clashes_shown and tracker.has_target():
		rects = tracker.rects()
	_canvas_area.clash_overlay.show_rects(rects)
	_sync_view_menu()


## Makes the document follow a target (M7-06; an empty profile id for none). A
## picture that does not suit it yet (size, palette, clashes) is offered for
## conversion first (ConvertTargetDialog).
func choose_target(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> void:
	if profile_id.is_empty():
		_session.clear_target()
		return
	if _session.suits_target(profile_id, mode_id, screen_id):
		_report(_session.set_target(profile_id, mode_id, screen_id))
		return
	var profile: TargetProfile = TargetProfiles.find(profile_id)
	var mode: TargetMode = profile.get_mode(mode_id) if profile != null else null
	var screen: TargetScreen = mode.get_screen(screen_id) if mode != null else null
	if screen == null:
		return
	var layer_count: int = 0
	for layer: Layer in _session.document.get_layers():
		if layer.kind != Layer.Kind.REFERENCE:
			layer_count += 1
	_converting = PackedStringArray([profile_id, mode_id, screen_id])
	_convert_dialog.prepare(profile.describe(mode, screen), _session.document.size, screen.size, layer_count)
	_convert_dialog.popup_centered()


## Converts to the target the convert dialog was about.
## The conversion runs on a worker thread while the work dialog shows.
func _on_convert_requested(fit: TargetConvert.Fit, flatten: bool, dithering: ColorMapper.Dithering,
		prepare: bool) -> void:
	var conversion: TargetConversion = _session.begin_target_conversion(StringName(_converting[0]),
		StringName(_converting[1]), StringName(_converting[2]), fit, flatten, dithering, prepare)
	if not conversion.problem.is_empty():
		_report(conversion.problem)
		return
	if not _work_dialog.run("Converting the picture to %s..." % conversion.target_name, conversion.compute,
			_converted.bind(conversion)):
		_session.drop_target_conversion(conversion)
		_report(EditorSession.PROBLEM_BUSY)


func _converted(conversion: TargetConversion) -> void:
	_report(_session.finish_target_conversion(conversion))


## The work dialog, for tests.
func work_dialog() -> WorkDialog:
	return _work_dialog


## Sets the target the convert dialog was about without converting, and says what
## does not suit it yet.
func _on_target_only_requested() -> void:
	var problem: String = _session.set_target(StringName(_converting[0]), StringName(_converting[1]),
		StringName(_converting[2]))
	if problem.is_empty():
		problem = "\n".join(TargetCheck.problems(_session.document))
	_report(problem)


## Image > Target: None, then a submenu per platform (TargetProfiles.platforms()).
## A platform with several profiles (Amiga OCS, Amiga ECS) shows each under a
## heading of its name; items are the mode and screen with the size.
func _fill_target_menu() -> void:
	_target_menu.clear(true)
	var document: Document = _session.document
	_target_menu.add_radio_check_item("None")
	_target_menu.set_item_metadata(0, "//")
	_target_menu.set_item_checked(0, not document.has_target())
	for platform: String in TargetProfiles.platforms():
		var submenu: PopupMenu = PopupMenu.new()
		submenu.name = platform.validate_node_name()
		var profiles: Array[TargetProfile] = TargetProfiles.of_platform(platform)
		var chosen: bool = false
		for profile: TargetProfile in profiles:
			if profiles.size() > 1:
				submenu.add_separator(profile.name)
			for mode: TargetMode in profile.modes:
				for screen: TargetScreen in mode.screens:
					submenu.add_radio_check_item("%s — %d×%d" % [profile.describe_mode(mode, screen), screen.size.x, screen.size.y])
					var at: int = submenu.item_count - 1
					submenu.set_item_metadata(at, "%s/%s/%s" % [profile.id, mode.id, screen.id])
					var checked: bool = document.target_profile == profile.id \
						and document.target_mode == mode.id and document.target_screen == screen.id
					submenu.set_item_checked(at, checked)
					chosen = chosen or checked
		submenu.index_pressed.connect(func(at: int) -> void:
			var ids: PackedStringArray = str(submenu.get_item_metadata(at)).split("/")
			choose_target(StringName(ids[0]), StringName(ids[1]), StringName(ids[2])))
		# The platform of the document's target is marked, as its items are hidden.
		_target_menu.add_submenu_node_item(("• %s" if chosen else "%s") % platform, submenu)


## The Image > Target submenu of a platform ("Amiga"), or null.
func target_submenu(platform: String) -> PopupMenu:
	return _target_menu.get_node_or_null(NodePath(platform.validate_node_name())) as PopupMenu


## Shows the attribute view (M7-05) chosen last, or the target's first; hides it
## when shown.
func toggle_attributes() -> void:
	var attributes: AttributeRenderer = _session.attributes
	if attributes.get_view() != null:
		attributes.show_view(&"")
		return
	var views: Array[AttributeView] = attributes.views()
	if views.is_empty():
		return
	var chosen: StringName = views[0].id
	for view: AttributeView in views:
		if view.id == _attribute_choice:
			chosen = view.id
	attributes.show_view(chosen)


## Shows the target's attribute view `view_id` (View > Choose Attribute View).
func choose_attributes(view_id: StringName) -> void:
	_attribute_choice = view_id
	_session.attributes.show_view(view_id)


## The Attribute tool (M7-08) works only with a target that has attributes to
## paint: greyed out otherwise.
func _sync_attribute_tool() -> void:
	var button: Button = _toolbox.get_button(&"attribute")
	if button != null:
		button.disabled = _session.paint_view() == null


## Uploads the flashing cells' second half (M7-07) and shows it when due.
func show_flash() -> void:
	_canvas_area.flash_layer.show_picture(_session.flash.get_image())
	_show_flash_half()


## FLASH follows the cycling clock: the swapped half shows every other
## FlashRenderer.seconds(), while cycling is on.
func _show_flash_half() -> void:
	var layer: AttributeLayer = _canvas_area.flash_layer
	layer.visible = layer.has_picture() and _clock.enabled and _session.flash.is_swapped(_clock.time)


## Draws the attribute view over the canvas, or takes it away.
func show_attributes() -> void:
	_canvas_area.attribute_layer.show_picture(_session.attributes.get_image())
	_sync_view_menu()


## Strokes wrap and the canvas shows 3×3 copies, or neither.
func set_tile_mode(on: bool) -> void:
	_session.tile_mode = on
	_canvas_area.set_tile_mode(on)
	_sync_view_menu()


## Opens a file, reporting any problem. Returns it, or an empty string.
func open_path(path: String) -> String:
	var problem: String = _session.open(path)
	if problem.is_empty():
		RecentFiles.add(path)
	if problem.is_empty() and not _session.open_warnings.is_empty():
		_report("\n\n".join(_session.open_warnings))
	_report(problem)
	return problem


## Loads a font file into the document for the Text tool; an image-grid font
## first asks for its cell size. Returns the problem reported, or "".
func load_font_from(path: String) -> String:
	if FontImport.is_grid(path):
		_pending_font = path
		_font_cell_dialog.popup_centered()
		return ""
	return finish_font_load(path, Vector2i(8, 8))


func finish_font_load(path: String, cell: Vector2i) -> String:
	var problem: String = _session.load_font(path, cell)
	if problem.is_empty():
		_tool_options.rebuild()
		if not _font_note_shown and is_inside_tree():
			_font_note_shown = true
			_report("The font file is now kept inside this document, so it looks the same on every computer. "
				+ "Sharing the document shares the font: its licence must allow that.")
	_report(problem)
	return problem


## Saves to a file (adding the .pforge extension if missing), reporting any
## problem. Returns it, or an empty string.
func save_to(path: String) -> String:
	var full: String = with_extension(path)
	var problem: String = _session.save(full)
	_report(problem)
	_update_title()
	if problem.is_empty():
		RecentFiles.add(full)
	var then: Callable = _after_save
	_after_save = Callable()
	if problem.is_empty() and then.is_valid():
		then.call()
	return problem


## The window title: the file name, with * while there are unsaved changes.
func window_title() -> String:
	return "%s%s — %s" % [document_name(), "*" if _session.document.dirty else "", APP_NAME]


## The document's file name, or Untitled.
func document_name() -> String:
	var path: String = _session.document.file_path
	return path.get_file() if not path.is_empty() else UNTITLED


static func with_extension(path: String) -> String:
	var extension: String = "." + DocumentFile.EXTENSION
	return path if path.to_lower().ends_with(extension) else path + extension


## The first existing .pforge file among command-line arguments, or "".
static func document_argument(args: PackedStringArray) -> String:
	for arg: String in args:
		if arg.get_extension().to_lower() == DocumentFile.EXTENSION and FileAccess.file_exists(arg):
			return arg
	return ""


## The UI scale for a screen's scale factor (2.0 on a Retina display), kept within
## what the UI supports.
static func ui_scale_for(screen_scale: float) -> float:
	return clampf(screen_scale, MIN_UI_SCALE, MAX_UI_SCALE)


## The UI scale for the preference (0: follow the screen) on a screen with this
## scale factor.
static func ui_scale_setting(setting: float, screen_scale: float) -> float:
	return clampf(setting, MIN_UI_SCALE, MAX_UI_SCALE) if setting > 0.0 else ui_scale_for(screen_scale)


## Left paints with the primary index, right with the secondary.
static func ink_for(button: MouseButton) -> Tool.Ink:
	return Tool.Ink.SECONDARY if button == MOUSE_BUTTON_RIGHT else Tool.Ink.PRIMARY


func _build() -> void:
	# Dialogs and menus are children, so they take the theme too.
	theme = AppTheme.named(AppTheme.DEFAULT)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)

	_menu_bar.prefer_global_menu = false
	# Keys go through the actions, with the other keys, not through the menus.
	_menu_bar.set_disable_shortcuts(true)
	_file_menu.name = "File"
	_menu_item(_file_menu, "New…", FileItem.NEW, &"new", [KEY_MASK_CMD_OR_CTRL | KEY_N], run_file_item.bind(FileItem.NEW))
	_menu_item(_file_menu, "Open…", FileItem.OPEN, &"open", [KEY_MASK_CMD_OR_CTRL | KEY_O], run_file_item.bind(FileItem.OPEN))
	_recent_menu.name = "Recent"
	_recent_menu.about_to_popup.connect(_fill_recent_menu)
	_recent_menu.id_pressed.connect(_on_recent_id)
	_file_menu.add_submenu_node_item("Open Recent", _recent_menu, RECENT_ITEM)
	_file_menu.add_separator()
	_menu_item(_file_menu, "Save", FileItem.SAVE, &"save", [KEY_MASK_CMD_OR_CTRL | KEY_S], run_file_item.bind(FileItem.SAVE))
	_menu_item(_file_menu, "Save As…", FileItem.SAVE_AS, &"save_as", [KEY_MASK_CMD_OR_CTRL | KEY_MASK_SHIFT | KEY_S], run_file_item.bind(FileItem.SAVE_AS))
	_file_menu.add_separator()
	_menu_item(_file_menu, "Import Picture…", FileItem.IMPORT, &"import", [], run_file_item.bind(FileItem.IMPORT))
	_menu_item(_file_menu, "Export Picture…", FileItem.EXPORT, &"export", [], run_file_item.bind(FileItem.EXPORT))
	_menu_item(_file_menu, "Export Truecolour PNG…", FileItem.EXPORT_RGBA, &"export_rgba", [], run_file_item.bind(FileItem.EXPORT_RGBA))
	_menu_item(_file_menu, "Export Layers as PNG…", FileItem.EXPORT_LAYERS, &"export_layers", [], run_file_item.bind(FileItem.EXPORT_LAYERS))
	_menu_item(_file_menu, "Export Animated GIF…", FileItem.EXPORT_ANIMATED_GIF, &"export_animated_gif", [], run_file_item.bind(FileItem.EXPORT_ANIMATED_GIF))
	_menu_item(_file_menu, "Export Sprite Strip…", FileItem.EXPORT_SPRITE_STRIP, &"export_sprite_strip", [], run_file_item.bind(FileItem.EXPORT_SPRITE_STRIP))
	_menu_item(_file_menu, "Export Sprite Grid…", FileItem.EXPORT_SPRITE_GRID, &"export_sprite_grid", [], run_file_item.bind(FileItem.EXPORT_SPRITE_GRID))
	_menu_item(_file_menu, "Export for Godot…", FileItem.EXPORT_GODOT, &"export_godot", [], run_file_item.bind(FileItem.EXPORT_GODOT))
	_menu_item(_file_menu, "Export for Target…", FileItem.EXPORT_TARGET, &"export_target", [], run_file_item.bind(FileItem.EXPORT_TARGET))
	_menu_syncs[_file_menu] = _sync_file_menu
	_file_menu.about_to_popup.connect(_sync_file_menu)
	_file_menu.id_pressed.connect(_on_file_menu_id)
	_menu_bar.add_child(_file_menu)
	_build_edit_menu()
	_build_image_menu()
	_build_layer_menu()
	_build_palette_menu()
	_build_select_menu()
	_build_view_menu()
	_build_help_menu()
	_add_other_actions()
	# Once every action is in.
	_preferences_dialog.set_actions(_actions)
	_shortcuts_window.set_actions(_actions)
	# The bar spans the window, so the menu colour runs the full width.
	var menu_strip: PanelContainer = PanelContainer.new()
	menu_strip.name = "MenuStrip"
	menu_strip.theme_type_variation = &"Strip"
	menu_strip.add_child(_menu_bar)
	column.add_child(menu_strip)

	var body: HBoxContainer = HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	column.add_child(body)
	body.add_child(_build_left_dock())
	_canvas_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_canvas_area)
	body.add_child(_build_right_dock())
	_palette_strip.set_session(_session)
	column.add_child(_palette_strip)
	_playback_bar.set_session(_session)
	_playback_bar.set_clock(_clock)
	column.add_child(_playback_bar)
	_status_bar.set_session(_session)
	column.add_child(_status_bar)
	_canvas_area.cursor_moved.connect(_status_bar.show_cursor)
	_canvas_area.zoom_changed.connect(_status_bar.show_zoom)
	_canvas_area.pointer_pressed.connect(_on_pointer_pressed)
	_canvas_area.pointer_dragged.connect(_session.drag)
	_canvas_area.pointer_released.connect(_on_pointer_released)
	_canvas_area.modifiers_changed.connect(_session.tools.set_modifiers)
	_canvas_area.symmetry_axis_dragged.connect(_session.set_symmetry_axis)
	_session.tools.stroke_changed.connect(_update_gradient_guide)
	add_child(_clock)
	_clock.time_changed.connect(_canvas_area.canvas.set_cycle_time)
	_clock.enabled_changed.connect(_canvas_area.canvas.set_cycling_enabled)
	_session.symmetry_changed.connect(_on_symmetry_changed)
	_session.selection_changed.connect(_update_selection_outline)
	_session.text_changed.connect(_on_text_changed)
	_session.problem_found.connect(_report)
	(_session.tools.get_tool(&"text") as TextTool).font_file_requested.connect(
		func() -> void: _font_dialog.popup_centered_ratio(0.6))
	_tool_options.option_changed.connect(_session.apply_text_options)
	_session.tools.tool_changed.connect(_on_tool_changed)
	_session.brush.changed.connect(_update_brush_cursor)
	_tool_options.option_changed.connect(_update_brush_cursor)
	_on_symmetry_changed()
	_update_brush_cursor()
	_actions.changed.connect(_show_keys)
	_show_keys()

	_session.clashes.changed.connect(show_clashes)
	show_clashes()
	_session.attributes.changed.connect(show_attributes)
	_session.attributes.changed.connect(_sync_attribute_tool)
	show_attributes()
	_sync_attribute_tool()
	_session.flash.changed.connect(show_flash)
	_clock.time_changed.connect(func(_t: float) -> void: _show_flash_half())
	_clock.enabled_changed.connect(func(_on: bool) -> void: _show_flash_half())
	show_flash()
	_new_dialog.create_requested.connect(_session.new_document)
	_new_dialog.target_requested.connect(func(profile_id: StringName, mode_id: StringName,
			screen_id: StringName) -> void: _report(_session.new_target_document(profile_id, mode_id, screen_id)))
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
	_discard_dialog.name = "UnsavedChanges"
	_discard_dialog.title = "Unsaved Changes"
	_discard_dialog.ok_button_text = "Save"
	_discard_dialog.add_button("Don't Save", false, "discard")
	_discard_dialog.confirmed.connect(save_then_continue)
	_discard_dialog.custom_action.connect(func(_action: StringName) -> void:
		_discard_dialog.hide()
		_on_discard_confirmed())
	_discard_dialog.canceled.connect(func() -> void: _after_discard = Callable())
	add_child(_discard_dialog)
	_save_dialog.canceled.connect(func() -> void: _after_save = Callable())
	_recovery_dialog.name = "Recovery"
	_recovery_dialog.restore_requested.connect(func(entry: Autosave.Entry) -> void:
		_confirm_discard(recover.bind(entry)))
	add_child(_recovery_dialog)
	_autosave_timer.name = "AutosaveTimer"
	_autosave_timer.timeout.connect(_on_autosave_timer)
	add_child(_autosave_timer)
	_palette_editor.set_session(_session)
	_palette_editor.ramp_requested.connect(open_ramp_editor)
	# Its eyedropper needs macOS's Screen Recording permission: warned about once.
	_palette_editor.visibility_changed.connect(func() -> void:
		if _palette_editor.visible:
			_screen_permission_dialog.offer.call_deferred())
	add_child(_palette_editor)
	_screen_permission_dialog.name = "ScreenPermissionDialog"
	add_child(_screen_permission_dialog)
	_ramp_editor.set_session(_session)
	add_child(_ramp_editor)
	_blend_dialog.set_session(_session)
	_blend_dialog.set_clock(_clock)
	add_child(_blend_dialog)
	_truecolor_dialog.set_session(_session)
	_truecolor_dialog.confirmed.connect(func() -> void: finish_truecolor_import())
	add_child(_truecolor_dialog)
	_layer_picture_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_layer_picture_dialog.use_native_dialog = true
	_layer_picture_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_layer_picture_dialog.title = "Import Picture as Layer"
	_layer_picture_dialog.filters = PictureFile.IMPORT_FILTERS
	_layer_picture_dialog.file_selected.connect(import_layer_from)
	add_child(_layer_picture_dialog)
	_from_image_dialog.set_session(_session)
	_from_image_dialog.confirmed.connect(func() -> void: _report(_from_image_dialog.apply()))
	add_child(_from_image_dialog)
	for dialog: FileDialog in [_palette_import_dialog, _palette_export_dialog, _palette_image_dialog]:
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.use_native_dialog = true
		add_child(dialog)
	_palette_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_palette_import_dialog.title = "Import Palette"
	_palette_import_dialog.filters = PackedStringArray(["*.pal, *.gpl, *.hex, *.act ; Palette files"])
	_palette_import_dialog.file_selected.connect(import_palette_from)
	_palette_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_palette_export_dialog.title = "Export Palette"
	_palette_export_dialog.filters = PaletteFile.FILTERS
	_palette_export_dialog.file_selected.connect(export_palette_to)
	_palette_image_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_palette_image_dialog.title = "Palette from Image"
	_palette_image_dialog.filters = PackedStringArray([IMAGE_FILTER])
	_palette_image_dialog.file_selected.connect(open_palette_image)
	_reference_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_reference_dialog.filters = PackedStringArray([IMAGE_FILTER])
	_reference_dialog.use_native_dialog = true
	_reference_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_reference_dialog.title = "Add Reference Image"
	_reference_dialog.file_selected.connect(add_reference_from)
	add_child(_reference_dialog)
	_font_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_font_dialog.use_native_dialog = true
	_font_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_font_dialog.title = "Load Font"
	_font_dialog.filters = FontImport.FILTERS
	_font_dialog.file_selected.connect(load_font_from)
	add_child(_font_dialog)
	for dialog: FileDialog in [_import_dialog, _export_dialog]:
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.use_native_dialog = true
		add_child(dialog)
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.title = "Import Picture"
	_import_dialog.filters = PictureImport.import_filters()
	_import_dialog.file_selected.connect(import_from)
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.file_selected.connect(export_to)
	_frames_dialog.title = "Animated GIF"
	_frames_dialog.ok_button_text = "All Frames"
	_frames_dialog.add_button("First Frame Only", false, "first")
	_frames_dialog.confirmed.connect(func() -> void: finish_import(_pending_import, true))
	_frames_dialog.custom_action.connect(func(_action: StringName) -> void:
		_frames_dialog.hide()
		finish_import(_pending_import, false))
	add_child(_frames_dialog)
	_ilbm_dialog.title = "Colour Cycling"
	_ilbm_dialog.ok_button_text = "Save Without Cycling"
	_ilbm_dialog.add_button("Export Animated GIF…", false, "gif")
	_ilbm_dialog.confirmed.connect(export_without_cycling)
	_ilbm_dialog.custom_action.connect(func(_action: StringName) -> void:
		_ilbm_dialog.hide()
		run_file_item(FileItem.EXPORT_ANIMATED_GIF))
	add_child(_ilbm_dialog)
	_choices_dialog.name = "ExportChoices"
	_choices_dialog.confirmed.connect(func() -> void:
		run_pending_export(_choices_dialog.get_fill_index(), _choices_dialog.get_palette()))
	add_child(_choices_dialog)
	_font_cell_dialog.title = "Font Cell Size"
	_font_cell_dialog.size_chosen.connect(func(cell: Vector2i) -> void: finish_font_load(_pending_font, cell))
	add_child(_font_cell_dialog)
	_resize_dialog.resize_requested.connect(_on_resize_requested)
	add_child(_resize_dialog)
	_work_dialog.name = "WorkDialog"
	add_child(_work_dialog)
	_convert_dialog.name = "ConvertTarget"
	_convert_dialog.convert_requested.connect(_on_convert_requested)
	_convert_dialog.target_only_requested.connect(_on_target_only_requested)
	add_child(_convert_dialog)
	_scale_dialog.name = "ScaleImage"
	_scale_dialog.scale_requested.connect(func(new_size: Vector2i) -> void: _session.scale_image(new_size))
	add_child(_scale_dialog)


func _build_left_dock() -> Control:
	var dock: PanelContainer = PanelContainer.new()
	dock.name = "LeftDock"
	dock.custom_minimum_size = Vector2(LEFT_DOCK_WIDTH, 0.0)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock.add_child(scroll)
	var stack: VBoxContainer = VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_toolbox.set_tools(_session.tools)
	stack.add_child(_toolbox)
	stack.add_child(_build_quick_actions())
	stack.add_child(HSeparator.new())
	_tool_options.set_session(_session)
	stack.add_child(_tool_options)
	return dock


func _build_quick_actions() -> Control:
	_quick_actions.name = "QuickActions"
	var names: PackedStringArray = ["Undo", "Redo", "Tile"]
	var icons: Array[StringName] = [&"undo", &"redo", &"tile"]
	for at: int in names.size():
		var button: Button = Button.new()
		button.name = names[at]
		button.icon = AppTheme.icon(icons[at])
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_quick_actions.add_child(button)
	var tile: Button = _quick_actions.get_node("Tile") as Button
	tile.toggle_mode = true
	(_quick_actions.get_node("Undo") as Button).pressed.connect(run_edit_item.bind(EditItem.UNDO))
	(_quick_actions.get_node("Redo") as Button).pressed.connect(run_edit_item.bind(EditItem.REDO))
	tile.pressed.connect(func() -> void: set_tile_mode(tile.button_pressed))
	return _quick_actions


## Adds a menu item and the action that runs it (see Actions.add()). The action
## can run when the item would not be greyed out.
func _menu_item(menu: PopupMenu, label: String, item: int, id: StringName, keys: Array[int], run: Callable,
		repeats: bool = false, check: bool = false) -> void:
	if check:
		menu.add_check_item(label, item)
	else:
		menu.add_item(label, item)
	var group: String = _menu_groups[menu] if _menu_groups.has(menu) else String(menu.name)
	_actions.add(id, label, group, keys, run, _item_enabled.bind(menu, item), repeats)
	var entry: MenuEntry = MenuEntry.new()
	entry.menu = menu
	entry.item = item
	entry.action = id
	_menu_entries.append(entry)


func _item_enabled(menu: PopupMenu, item: int) -> bool:
	if _menu_syncs.has(menu):
		_menu_syncs[menu].call()
	return not menu.is_item_disabled(menu.get_item_index(item))


## The actions no menu lists: tools, colours, cycling and Escape.
func _add_other_actions() -> void:
	var tools: ToolManager = _session.tools
	for tool: Tool in tools.get_tools():
		var keys: Array[int] = []
		if tool.key != KEY_NONE:
			keys.append(tool.key)
		_actions.add(tool_action(tool.id), tool.label, "Tools", keys, tools.select.bind(tool.id),
			func() -> bool: return not tools.is_busy())
	_actions.add(&"swap_colors", "Swap Primary and Secondary", "Palette", [KEY_X], _session.swap_colors)
	_actions.add(&"toggle_cycling", "Colour Cycling On/Off", "Playback", [KEY_TAB],
		func() -> void: _clock.enabled = not _clock.enabled)
	_actions.add(&"cancel", "Cancel Stroke or Floating Pixels", "Canvas", [KEY_ESCAPE], cancel)


## The action that picks a tool.
static func tool_action(tool_id: StringName) -> StringName:
	return StringName("tool_" + String(tool_id))


## Shows the actions' keys in the menus and tooltips.
func _show_keys() -> void:
	for entry: MenuEntry in _menu_entries:
		var action: Actions.Action = _actions.get_action(entry.action)
		var key: int = action.keys[0] if not action.keys.is_empty() else KEY_NONE
		entry.menu.set_item_accelerator(entry.menu.get_item_index(entry.item), key as Key)
	var texts: Dictionary[StringName, String] = {}
	for tool: Tool in _session.tools.get_tools():
		texts[tool.id] = _actions.first_key_text(tool_action(tool.id))
	_toolbox.show_keys(texts)
	if _quick_actions.get_child_count() > 0:
		(_quick_actions.get_node("Undo") as Button).tooltip_text = _with_key("Undo", &"undo")
		(_quick_actions.get_node("Redo") as Button).tooltip_text = _with_key("Redo", &"redo")
		(_quick_actions.get_node("Tile") as Button).tooltip_text = \
			_with_key("Tile Mode: the picture repeats around itself", &"tile_mode")


## "Undo (⌘Z)", or the text alone when the action has no key.
func _with_key(text: String, id: StringName) -> String:
	var key: String = _actions.first_key_text(id)
	return text if key.is_empty() else "%s (%s)" % [text, key]


func _sync_quick_actions() -> void:
	if _quick_actions.get_child_count() == 0:
		return  # The menus are built before the toolbox.
	var stack: UndoStack = _session.undo_stack
	(_quick_actions.get_node("Undo") as Button).disabled = not stack.can_undo()
	(_quick_actions.get_node("Redo") as Button).disabled = not stack.can_redo()
	(_quick_actions.get_node("Tile") as Button).set_pressed_no_signal(_session.tile_mode)


func _build_right_dock() -> Control:
	var dock: PanelContainer = PanelContainer.new()
	dock.name = "RightDock"
	dock.custom_minimum_size = Vector2(RIGHT_DOCK_WIDTH, 0.0)
	_layers_panel.set_session(_session)
	_layers_panel.problem.connect(_report)
	_layers_panel.reference_requested.connect(run_layer_item.bind(LayerItem.REFERENCE))
	_layers_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var stack: VBoxContainer = VBoxContainer.new()
	dock.add_child(stack)
	stack.add_child(_layers_panel)
	stack.add_child(HSeparator.new())
	_cycle_range_panel.set_session(_session)
	_cycle_range_panel.problem.connect(_report)
	_cycle_range_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_cycle_range_panel)
	var preview_line: HSeparator = HSeparator.new()
	preview_line.name = "PreviewLine"
	stack.add_child(preview_line)
	_preview.set_clock(_clock)
	stack.add_child(_preview)
	return dock


func _build_palette_menu() -> void:
	_palette_menu.name = "Palette"
	_menu_item(_palette_menu, "Edit Palette…", PaletteItem.EDIT, &"palette_edit", [], run_palette_item.bind(PaletteItem.EDIT))
	_menu_item(_palette_menu, "Ramp Editor…", PaletteItem.RAMP, &"palette_ramp", [], run_palette_item.bind(PaletteItem.RAMP))
	_menu_item(_palette_menu, "Palette Blend…", PaletteItem.BLEND, &"palette_blend", [], run_palette_item.bind(PaletteItem.BLEND))
	_menu_item(_palette_menu, "Use Primary as Background", PaletteItem.BACKGROUND, &"primary_as_background", [], run_palette_item.bind(PaletteItem.BACKGROUND))
	_palette_menu.add_separator()
	_menu_item(_palette_menu, "Import Palette…", PaletteItem.IMPORT, &"palette_import", [], run_palette_item.bind(PaletteItem.IMPORT))
	_menu_item(_palette_menu, "Export Palette…", PaletteItem.EXPORT, &"palette_export", [], run_palette_item.bind(PaletteItem.EXPORT))
	_menu_item(_palette_menu, "Palette from Image…", PaletteItem.FROM_IMAGE, &"palette_from_image", [], run_palette_item.bind(PaletteItem.FROM_IMAGE))
	_palette_menu.id_pressed.connect(func(id: int) -> void: run_palette_item(id as PaletteItem))
	_palette_menu.add_separator()
	_builtin_menu.name = "Builtin"
	var builtins: Array[BuiltinPalettes.Entry] = BuiltinPalettes.all()
	for at: int in builtins.size():
		_builtin_menu.add_item(builtins[at].label, at)
	_builtin_menu.id_pressed.connect(func(id: int) -> void: use_builtin_palette(builtins[id].id))
	_palette_menu.add_submenu_node_item("Use Built-in Palette", _builtin_menu)
	_menu_bar.add_child(_palette_menu)


## Replaces the document's palette with a built-in one, reporting any problem.
func use_builtin_palette(palette_id: StringName) -> void:
	_report(_session.use_builtin_palette(palette_id))


func run_palette_item(item: PaletteItem) -> void:
	match item:
		PaletteItem.EDIT:
			_palette_editor.popup_centered()
		PaletteItem.RAMP:
			open_ramp_editor(_palette_editor.grid.selected)
		PaletteItem.IMPORT:
			_palette_import_dialog.popup_centered_ratio(0.6)
		PaletteItem.EXPORT:
			_palette_export_dialog.current_file = _session.document.get_palette().name.validate_filename() + ".gpl"
			_palette_export_dialog.popup_centered_ratio(0.6)
		PaletteItem.FROM_IMAGE:
			_palette_image_dialog.popup_centered_ratio(0.6)
		PaletteItem.BLEND:
			_blend_dialog.popup_centered()
		PaletteItem.BACKGROUND:
			_report(_session.set_background(_session.document.primary_index))


## Makes the palette in a .pal, .gpl, .hex or .act file the active one. Returns
## the problem reported, or an empty string.
func import_palette_from(path: String) -> String:
	var problem: String = _session.import_palette(path)
	_report(problem)
	return problem


## Returns the problem reported, or an empty string.
func export_palette_to(path: String) -> String:
	var problem: String = _session.export_palette(path)
	_report(problem)
	return problem


## Reads a picture and shows the Palette from Image dialog for it. Returns the
## problem reported, or an empty string.
func open_palette_image(path: String) -> String:
	var picture: Image = Image.load_from_file(path)
	if picture == null or picture.is_empty():
		var problem: String = "\"%s\" could not be read as a picture." % path.get_file()
		_report(problem)
		return problem
	_from_image_dialog.prepare(picture, path.get_file().get_basename())
	_from_image_dialog.popup_centered()
	return ""


## Opens the ramp editor for a ramp starting at entry `first`.
func open_ramp_editor(first: int) -> void:
	_ramp_editor.prepare(first)
	_ramp_editor.popup_centered()


func _build_layer_menu() -> void:
	_layer_menu.name = "Layer"
	_menu_item(_layer_menu, "New Layer", LayerItem.NEW, &"layer_new", [], run_layer_item.bind(LayerItem.NEW))
	_menu_item(_layer_menu, "Duplicate Layer", LayerItem.DUPLICATE, &"layer_duplicate", [], run_layer_item.bind(LayerItem.DUPLICATE))
	_menu_item(_layer_menu, "Delete Layer", LayerItem.DELETE, &"layer_delete", [], run_layer_item.bind(LayerItem.DELETE))
	_menu_item(_layer_menu, "Rename Layer…", LayerItem.RENAME, &"layer_rename", [], run_layer_item.bind(LayerItem.RENAME))
	_layer_menu.add_separator()
	_menu_item(_layer_menu, "Move Up", LayerItem.MOVE_UP, &"layer_move_up", [], run_layer_item.bind(LayerItem.MOVE_UP))
	_menu_item(_layer_menu, "Move Down", LayerItem.MOVE_DOWN, &"layer_move_down", [], run_layer_item.bind(LayerItem.MOVE_DOWN))
	_layer_menu.add_separator()
	_menu_item(_layer_menu, "Merge Down", LayerItem.MERGE_DOWN, &"layer_merge_down", [], run_layer_item.bind(LayerItem.MERGE_DOWN))
	_menu_item(_layer_menu, "Flatten Visible", LayerItem.FLATTEN, &"layer_flatten", [], run_layer_item.bind(LayerItem.FLATTEN))
	_layer_menu.add_separator()
	_menu_item(_layer_menu, "Import Picture as Layer…", LayerItem.IMPORT_PICTURE, &"layer_import_picture", [], run_layer_item.bind(LayerItem.IMPORT_PICTURE))
	_menu_item(_layer_menu, "Add Reference Image…", LayerItem.REFERENCE, &"layer_reference", [], run_layer_item.bind(LayerItem.REFERENCE))
	_menu_item(_layer_menu, "Convert Text to Pixel Layer", LayerItem.CONVERT_TEXT, &"layer_convert_text", [], run_layer_item.bind(LayerItem.CONVERT_TEXT))
	_menu_syncs[_layer_menu] = _sync_layer_menu
	_layer_menu.about_to_popup.connect(_sync_layer_menu)
	_layer_menu.id_pressed.connect(func(id: int) -> void: run_layer_item(id as LayerItem))
	_menu_bar.add_child(_layer_menu)


## Greys out what cannot be done now; the 32-layer limit shows in the item text.
func _sync_layer_menu() -> void:
	var document: Document = _session.document
	var count: int = document.layer_count()
	var at: int = document.index_of(_session.get_active_layer())
	var full: bool = document.is_full()
	for item: LayerItem in [LayerItem.NEW, LayerItem.DUPLICATE, LayerItem.REFERENCE]:
		_layer_menu.set_item_disabled(_layer_menu.get_item_index(item), full)
	_layer_menu.set_item_text(_layer_menu.get_item_index(LayerItem.NEW),
		"New Layer (32 layers: full)" if full else "New Layer")
	_layer_menu.set_item_disabled(_layer_menu.get_item_index(LayerItem.DELETE), count <= 1)
	_layer_menu.set_item_disabled(_layer_menu.get_item_index(LayerItem.MOVE_UP), at < 0 or at >= count - 1)
	_layer_menu.set_item_disabled(_layer_menu.get_item_index(LayerItem.MOVE_DOWN), at <= 0)
	_layer_menu.set_item_disabled(_layer_menu.get_item_index(LayerItem.MERGE_DOWN), at <= 0)
	var active: Layer = _session.get_active_layer()
	_layer_menu.set_item_disabled(_layer_menu.get_item_index(LayerItem.CONVERT_TEXT),
		active == null or active.kind != Layer.Kind.TEXT)


func _build_image_menu() -> void:
	_image_menu.name = "Image"
	_menu_item(_image_menu, "Resize Canvas…", ImageItem.RESIZE, &"resize_canvas", [], run_image_item.bind(ImageItem.RESIZE))
	_menu_item(_image_menu, "Scale Image…", ImageItem.SCALE, &"scale_image", [], run_image_item.bind(ImageItem.SCALE))
	_image_menu.add_separator()
	_menu_item(_image_menu, "Flip Horizontal", ImageItem.FLIP_HORIZONTAL, &"image_flip_horizontal", [], run_image_item.bind(ImageItem.FLIP_HORIZONTAL))
	_menu_item(_image_menu, "Flip Vertical", ImageItem.FLIP_VERTICAL, &"image_flip_vertical", [], run_image_item.bind(ImageItem.FLIP_VERTICAL))
	_image_menu.add_separator()
	_menu_item(_image_menu, "Rotate 90° Clockwise", ImageItem.ROTATE_CLOCKWISE, &"image_rotate_clockwise", [], run_image_item.bind(ImageItem.ROTATE_CLOCKWISE))
	_menu_item(_image_menu, "Rotate 90° Counter-clockwise", ImageItem.ROTATE_COUNTERCLOCKWISE, &"image_rotate_counterclockwise", [], run_image_item.bind(ImageItem.ROTATE_COUNTERCLOCKWISE))
	_image_menu.add_separator()
	_menu_item(_image_menu, "Crop to Selection", ImageItem.CROP, &"crop", [], run_image_item.bind(ImageItem.CROP))
	_image_menu.add_separator()
	_target_menu.name = "Target"
	_target_menu.index_pressed.connect(func(at: int) -> void:
		if at == 0:
			choose_target(&"", &"", &""))
	_image_menu.add_submenu_node_item("Target", _target_menu, ImageItem.TARGET)
	_menu_item(_image_menu, "Strict Mode", ImageItem.STRICT, &"strict_mode", [], run_image_item.bind(ImageItem.STRICT), false, true)
	_menu_item(_image_menu, "Fix Clashes", ImageItem.FIX_CLASHES, &"fix_clashes", [], run_image_item.bind(ImageItem.FIX_CLASHES))
	_menu_item(_image_menu, "Toggle Flash", ImageItem.FLASH, &"toggle_flash", [], run_image_item.bind(ImageItem.FLASH))
	_menu_syncs[_image_menu] = _sync_image_menu
	_image_menu.about_to_popup.connect(_sync_image_menu)
	_image_menu.id_pressed.connect(func(id: int) -> void: run_image_item(id as ImageItem))
	_menu_bar.add_child(_image_menu)


func _sync_image_menu() -> void:
	_image_menu.set_item_disabled(_image_menu.get_item_index(ImageItem.CROP),
		not _session.selection.has_selection() and not _session.is_floating())
	_set_checked(_image_menu, ImageItem.STRICT, _session.strict)
	_fill_target_menu()
	_image_menu.set_item_disabled(_image_menu.get_item_index(ImageItem.STRICT), _session.target_choice() == null)
	_image_menu.set_item_disabled(_image_menu.get_item_index(ImageItem.FIX_CLASHES), _session.clashes.count() == 0)
	_image_menu.set_item_disabled(_image_menu.get_item_index(ImageItem.FLASH),
		_session.flash_cell() == Vector2i.ZERO or not _session.selection.has_selection())


func _build_edit_menu() -> void:
	_edit_menu.name = "Edit"
	_menu_item(_edit_menu, "Undo", EditItem.UNDO, &"undo", [KEY_MASK_CMD_OR_CTRL | KEY_Z], run_edit_item.bind(EditItem.UNDO), true)
	_menu_item(_edit_menu, "Redo", EditItem.REDO, &"redo", [KEY_MASK_CMD_OR_CTRL | KEY_MASK_SHIFT | KEY_Z, KEY_MASK_CMD_OR_CTRL | KEY_Y], run_edit_item.bind(EditItem.REDO), true)
	_edit_menu.add_separator()
	_menu_item(_edit_menu, "Cut", EditItem.CUT, &"cut", [KEY_MASK_CMD_OR_CTRL | KEY_X], run_edit_item.bind(EditItem.CUT))
	_menu_item(_edit_menu, "Copy", EditItem.COPY, &"copy", [KEY_MASK_CMD_OR_CTRL | KEY_C], run_edit_item.bind(EditItem.COPY))
	_menu_item(_edit_menu, "Paste", EditItem.PASTE, &"paste", [KEY_MASK_CMD_OR_CTRL | KEY_V], run_edit_item.bind(EditItem.PASTE))
	_menu_item(_edit_menu, "Delete", EditItem.DELETE, &"delete", [KEY_DELETE, KEY_BACKSPACE], run_edit_item.bind(EditItem.DELETE))
	_edit_menu.add_separator()
	_menu_item(_edit_menu, "Fill Selection with Primary", EditItem.FILL, &"fill", [], run_edit_item.bind(EditItem.FILL))
	_menu_item(_edit_menu, "Replace Secondary with Primary", EditItem.REPLACE_INDEX, &"replace_index", [], run_edit_item.bind(EditItem.REPLACE_INDEX))
	_edit_menu.add_separator()
	_brush_menu.name = "Brush"
	_menu_groups[_brush_menu] = "Edit > Brush"
	_menu_item(_brush_menu, "Make Brush from Selection", BrushItem.MAKE, &"make_brush", [KEY_MASK_CMD_OR_CTRL | KEY_B], run_brush_item.bind(BrushItem.MAKE))
	_brush_menu.add_separator()
	_menu_item(_brush_menu, "Flip Horizontal", BrushItem.FLIP_HORIZONTAL, &"brush_flip_horizontal", [], run_brush_item.bind(BrushItem.FLIP_HORIZONTAL))
	_menu_item(_brush_menu, "Flip Vertical", BrushItem.FLIP_VERTICAL, &"brush_flip_vertical", [], run_brush_item.bind(BrushItem.FLIP_VERTICAL))
	_menu_item(_brush_menu, "Rotate 90° Clockwise", BrushItem.ROTATE_CLOCKWISE, &"brush_rotate_clockwise", [], run_brush_item.bind(BrushItem.ROTATE_CLOCKWISE))
	_menu_item(_brush_menu, "Rotate 90° Counter-clockwise", BrushItem.ROTATE_COUNTERCLOCKWISE, &"brush_rotate_counterclockwise", [], run_brush_item.bind(BrushItem.ROTATE_COUNTERCLOCKWISE))
	_menu_item(_brush_menu, "Double Size", BrushItem.DOUBLE, &"brush_double", [], run_brush_item.bind(BrushItem.DOUBLE))
	_menu_item(_brush_menu, "Halve Size", BrushItem.HALVE, &"brush_halve", [], run_brush_item.bind(BrushItem.HALVE))
	_brush_menu.add_separator()
	_menu_item(_brush_menu, "Use Built-in Brush", BrushItem.BUILTIN, &"brush_builtin", [], run_brush_item.bind(BrushItem.BUILTIN))
	_menu_syncs[_brush_menu] = _sync_brush_menu
	_brush_menu.about_to_popup.connect(_sync_brush_menu)
	_brush_menu.id_pressed.connect(func(id: int) -> void: run_brush_item(id as BrushItem))
	_edit_menu.add_submenu_node_item("Brush", _brush_menu)
	_edit_menu.add_separator()
	_menu_item(_edit_menu, "Preferences…", EditItem.PREFERENCES, &"preferences", [KEY_MASK_CMD_OR_CTRL | KEY_COMMA],
		run_edit_item.bind(EditItem.PREFERENCES))
	_preferences_dialog.name = "Preferences"
	_preferences_dialog.previewed.connect(apply_settings)
	add_child(_preferences_dialog)
	_menu_syncs[_edit_menu] = _sync_edit_menu
	_edit_menu.about_to_popup.connect(_sync_edit_menu)
	_edit_menu.id_pressed.connect(func(id: int) -> void: run_edit_item(id as EditItem))
	_menu_bar.add_child(_edit_menu)


## Names the steps undo and redo would take, and greys out what cannot be done.
func _sync_edit_menu() -> void:
	var stack: UndoStack = _session.undo_stack
	var selected: bool = _session.selection.has_selection() or _session.is_floating()
	_edit_menu.set_item_text(_edit_menu.get_item_index(EditItem.UNDO),
		"Undo %s" % stack.undo_label() if stack.can_undo() else "Undo")
	_edit_menu.set_item_text(_edit_menu.get_item_index(EditItem.REDO),
		"Redo %s" % stack.redo_label() if stack.can_redo() else "Redo")
	_edit_menu.set_item_disabled(_edit_menu.get_item_index(EditItem.UNDO),
		not stack.can_undo() and not _session.is_floating())
	_edit_menu.set_item_disabled(_edit_menu.get_item_index(EditItem.REDO), not stack.can_redo())
	for item: EditItem in [EditItem.CUT, EditItem.COPY, EditItem.DELETE, EditItem.FILL]:
		_edit_menu.set_item_disabled(_edit_menu.get_item_index(item), not selected)
	_edit_menu.set_item_disabled(_edit_menu.get_item_index(EditItem.PASTE), _session.clipboard.is_empty())


func _sync_brush_menu() -> void:
	var selected: bool = _session.selection.has_selection() or _session.is_floating()
	var custom: bool = _session.brush.custom != null
	_brush_menu.set_item_disabled(_brush_menu.get_item_index(BrushItem.MAKE), not selected)
	for item: BrushItem in [BrushItem.FLIP_HORIZONTAL, BrushItem.FLIP_VERTICAL, BrushItem.ROTATE_CLOCKWISE,
			BrushItem.ROTATE_COUNTERCLOCKWISE, BrushItem.DOUBLE, BrushItem.HALVE]:
		_brush_menu.set_item_disabled(_brush_menu.get_item_index(item), not custom)
	_brush_menu.set_item_disabled(_brush_menu.get_item_index(BrushItem.BUILTIN),
		_session.brush.shape != Brush.Shape.CUSTOM)


func _build_select_menu() -> void:
	_select_menu.name = "Select"
	_menu_item(_select_menu, "Select All", SelectItem.ALL, &"select_all", [KEY_MASK_CMD_OR_CTRL | KEY_A], run_select_item.bind(SelectItem.ALL))
	_menu_item(_select_menu, "Deselect", SelectItem.NONE, &"deselect", [KEY_MASK_CMD_OR_CTRL | KEY_D], run_select_item.bind(SelectItem.NONE))
	_menu_item(_select_menu, "Invert Selection", SelectItem.INVERT, &"invert_selection", [KEY_MASK_CMD_OR_CTRL | KEY_MASK_SHIFT | KEY_I], run_select_item.bind(SelectItem.INVERT))
	_select_menu.add_separator()
	_menu_item(_select_menu, "Flip Horizontal", SelectItem.FLIP_HORIZONTAL, &"selection_flip_horizontal", [], run_select_item.bind(SelectItem.FLIP_HORIZONTAL))
	_menu_item(_select_menu, "Flip Vertical", SelectItem.FLIP_VERTICAL, &"selection_flip_vertical", [], run_select_item.bind(SelectItem.FLIP_VERTICAL))
	_menu_item(_select_menu, "Rotate 90° Clockwise", SelectItem.ROTATE_CLOCKWISE, &"selection_rotate_clockwise", [], run_select_item.bind(SelectItem.ROTATE_CLOCKWISE))
	_menu_item(_select_menu, "Rotate 90° Counter-clockwise", SelectItem.ROTATE_COUNTERCLOCKWISE, &"selection_rotate_counterclockwise", [], run_select_item.bind(SelectItem.ROTATE_COUNTERCLOCKWISE))
	_select_menu.add_separator()
	_menu_item(_select_menu, "Drop Floating Pixels", SelectItem.COMMIT, &"commit", [KEY_ENTER, KEY_KP_ENTER], run_select_item.bind(SelectItem.COMMIT))
	_menu_item(_select_menu, "Cancel Floating Pixels", SelectItem.CANCEL, &"cancel_float", [], run_select_item.bind(SelectItem.CANCEL))
	_menu_syncs[_select_menu] = _sync_select_menu
	_select_menu.about_to_popup.connect(_sync_select_menu)
	_select_menu.id_pressed.connect(func(id: int) -> void: run_select_item(id as SelectItem))
	_menu_bar.add_child(_select_menu)


func _sync_select_menu() -> void:
	var floating: bool = _session.is_floating()
	var selected: bool = _session.selection.has_selection() or floating
	_select_menu.set_item_disabled(_select_menu.get_item_index(SelectItem.NONE), not selected)
	for item: SelectItem in [SelectItem.FLIP_HORIZONTAL, SelectItem.FLIP_VERTICAL, SelectItem.ROTATE_CLOCKWISE,
			SelectItem.ROTATE_COUNTERCLOCKWISE]:
		_select_menu.set_item_disabled(_select_menu.get_item_index(item), not selected)
	for item: SelectItem in [SelectItem.COMMIT, SelectItem.CANCEL]:
		_select_menu.set_item_disabled(_select_menu.get_item_index(item), not floating)


func _build_view_menu() -> void:
	_view_menu.name = "View"
	_menu_item(_view_menu, "Aspect Correction", ViewItem.ASPECT_CORRECTION, &"aspect_correction", [], run_view_item.bind(ViewItem.ASPECT_CORRECTION), false, true)
	_view_menu.add_separator()
	_menu_item(_view_menu, "Pixel Grid", ViewItem.PIXEL_GRID, &"pixel_grid", [], run_view_item.bind(ViewItem.PIXEL_GRID), false, true)
	_menu_item(_view_menu, "Cell Grid", ViewItem.CELL_GRID, &"cell_grid", [], run_view_item.bind(ViewItem.CELL_GRID), false, true)
	_menu_item(_view_menu, "Clash Overlay", ViewItem.CLASHES, &"clash_overlay", [], run_view_item.bind(ViewItem.CLASHES), false, true)
	_menu_item(_view_menu, "Attribute View", ViewItem.ATTRIBUTES, &"attribute_view", [], run_view_item.bind(ViewItem.ATTRIBUTES), false, true)
	_attribute_menu.name = "AttributeViews"
	_attribute_menu.index_pressed.connect(func(at: int) -> void:
		choose_attributes(StringName(str(_attribute_menu.get_item_metadata(at)))))
	_view_menu.add_submenu_node_item("Choose Attribute View", _attribute_menu, ViewItem.ATTRIBUTE_KINDS)
	_view_menu.add_separator()
	_menu_item(_view_menu, "Tile Mode", ViewItem.TILE_MODE, &"tile_mode", [], run_view_item.bind(ViewItem.TILE_MODE), false, true)
	_view_menu.add_separator()
	_menu_item(_view_menu, "1× Preview", ViewItem.PREVIEW, &"preview", [], run_view_item.bind(ViewItem.PREVIEW), false, true)
	_view_menu.id_pressed.connect(func(id: int) -> void: run_view_item(id as ViewItem))
	_menu_bar.add_child(_view_menu)
	_canvas_area.grid.pixel_grid = true
	_sync_view_menu()


## Runs `then` now, or after the user agrees to lose unsaved changes.
func _confirm_discard(then: Callable) -> void:
	if not _session.document.dirty:
		then.call()
		return
	_after_discard = then
	_discard_dialog.dialog_text = "%s has unsaved changes. Save them first?" % document_name()
	_discard_dialog.reset_size()
	_discard_dialog.popup_centered()


## "Save" in the unsaved-changes question: saves (asking for a file name when the
## document has none), then does what was asked.
func save_then_continue() -> void:
	var then: Callable = _after_discard
	_after_discard = Callable()
	var path: String = _session.document.file_path
	if path.is_empty():
		_after_save = then
		run_file_item(FileItem.SAVE_AS)
	elif save_to(path).is_empty() and then.is_valid():
		then.call()


func _on_discard_confirmed() -> void:
	var then: Callable = _after_discard
	_after_discard = Callable()
	if then.is_valid():
		then.call()


func _report(problem: String) -> void:
	if not problem.is_empty() and is_inside_tree():
		_error_dialog.dialog_text = problem
		_error_dialog.popup_centered()


func _build_help_menu() -> void:
	_help_menu.name = "Help"
	_menu_item(_help_menu, "PixelForge Manual", HelpItem.MANUAL, &"manual", [KEY_F1], run_help_item.bind(HelpItem.MANUAL))
	_menu_item(_help_menu, "Keyboard Shortcuts…", HelpItem.SHORTCUTS, &"shortcuts_list", [],
		run_help_item.bind(HelpItem.SHORTCUTS))
	_help_menu.add_separator()
	_menu_item(_help_menu, "Licences…", HelpItem.LICENSES, &"licenses", [], run_help_item.bind(HelpItem.LICENSES))
	_menu_item(_help_menu, "About PixelForge…", HelpItem.ABOUT, &"about", [], run_help_item.bind(HelpItem.ABOUT))
	_help_menu.id_pressed.connect(func(id: int) -> void: run_help_item(id as HelpItem))
	_menu_bar.add_child(_help_menu)
	_about_dialog.name = "About"
	_about_dialog.title = "About PixelForge"
	_about_dialog.dialog_text = about_text()
	_about_dialog.add_button("Licences…", true, "licenses")
	_about_dialog.custom_action.connect(func(_action: StringName) -> void:
		_about_dialog.hide()
		run_help_item(HelpItem.LICENSES))
	add_child(_about_dialog)
	_shortcuts_window.name = "ShortcutsList"
	_shortcuts_window.change_requested.connect(open_shortcut_preferences)
	add_child(_shortcuts_window)


func run_help_item(item: HelpItem) -> void:
	match item:
		HelpItem.MANUAL:
			get_manual_window().popup_centered()
		HelpItem.SHORTCUTS:
			_shortcuts_window.popup_centered()
		HelpItem.LICENSES:
			get_licenses_dialog().popup_centered()
		HelpItem.ABOUT:
			_about_dialog.popup_centered()


## The manual window, made the first time it is wanted (it reads the manual).
func get_manual_window() -> ManualWindow:
	if _manual_window == null:
		_manual_window = ManualWindow.new()
		_manual_window.name = "Manual"
		add_child(_manual_window)
	return _manual_window


## The licences, made the first time they are wanted.
func get_licenses_dialog() -> LicensesDialog:
	if _licenses_dialog == null:
		_licenses_dialog = LicensesDialog.new()
		_licenses_dialog.name = "Licences"
		add_child(_licenses_dialog)
	return _licenses_dialog


func get_shortcuts_window() -> ShortcutsWindow:
	return _shortcuts_window


## Preferences, open at the Shortcuts page.
func open_shortcut_preferences() -> void:
	run_edit_item(EditItem.PREFERENCES)
	_preferences_dialog.show_page(PreferencesDialog.PAGES.find("Shortcuts"))


## Name, version and what the app is built with.
static func about_text() -> String:
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	var godot: String = Engine.get_version_info().get("string", "")
	return "PixelForge %s\n\nAn indexed-colour pixel-art editor with colour cycling.\n\nMade with Godot Engine %s." \
		% [version, godot]


func _sync_view_menu() -> void:
	var grid: GridOverlay = _canvas_area.grid
	_set_checked(_view_menu, ViewItem.ASPECT_CORRECTION, _canvas_area.is_aspect_correction())
	_set_checked(_view_menu, ViewItem.PIXEL_GRID, grid.pixel_grid)
	_set_checked(_view_menu, ViewItem.CELL_GRID, grid.cell_grid)
	_set_checked(_view_menu, ViewItem.TILE_MODE, _session.tile_mode)
	_set_checked(_view_menu, ViewItem.CLASHES, _clashes_shown)
	_view_menu.set_item_disabled(_view_menu.get_item_index(ViewItem.CLASHES), not _session.clashes.has_target())
	var views: Array[AttributeView] = _session.attributes.views()
	var shown: AttributeView = _session.attributes.get_view()
	_set_checked(_view_menu, ViewItem.ATTRIBUTES, shown != null)
	_view_menu.set_item_disabled(_view_menu.get_item_index(ViewItem.ATTRIBUTES), views.is_empty())
	_view_menu.set_item_disabled(_view_menu.get_item_index(ViewItem.ATTRIBUTE_KINDS), views.size() < 2)
	_attribute_menu.clear()
	for view: AttributeView in views:
		_attribute_menu.add_radio_check_item(view.name)
		var at: int = _attribute_menu.item_count - 1
		_attribute_menu.set_item_metadata(at, String(view.id))
		_attribute_menu.set_item_checked(at, shown == view)
	_set_checked(_view_menu, ViewItem.PREVIEW, _preview.visible)
	_sync_quick_actions()


static func _set_checked(menu: PopupMenu, id: int, on: bool) -> void:
	menu.set_item_checked(menu.get_item_index(id), on)


func _on_resize_requested(new_size: Vector2i, anchor: Vector2i) -> void:
	_session.resize_canvas(new_size, anchor)


func _on_file_menu_id(id: int) -> void:
	run_file_item(id as FileItem)


func _on_document_changed() -> void:
	if _shown_document != null:
		_shown_document.dirty_changed.disconnect(_on_dirty_changed)
	_shown_document = _session.document
	_shown_document.dirty_changed.connect(_on_dirty_changed)
	if _shown_stack != null and _shown_stack.changed.is_connected(_sync_quick_actions):
		_shown_stack.changed.disconnect(_sync_quick_actions)
		_shown_stack.changed.disconnect(_on_edited)
	_shown_stack = _session.undo_stack
	_shown_stack.changed.connect(_sync_quick_actions)
	_shown_stack.changed.connect(_on_edited)
	# The autosave was of the document before, which was saved or given up.
	_autosave.remove()
	_autosave_pending = _shown_document.dirty
	_sync_quick_actions()
	_export_name = ""
	_canvas_area.set_document(_shown_document)
	_preview.set_document(_shown_document)
	_status_bar.show_zoom(_canvas_area.layout.zoom)
	_update_selection_outline()
	# Each document starts its cycling from time 0.
	_clock.rewind()
	_update_title()
	if _view_menu.item_count > 0:
		_sync_view_menu()


func _on_dirty_changed(dirty: bool) -> void:
	if dirty:
		_autosave_pending = true
	else:
		# Saved: nothing to recover.
		_autosave.remove()
		_autosave_pending = false
	_update_title()


func _update_title() -> void:
	if is_inside_tree():
		get_window().title = window_title()


## The text being typed on the canvas, and its settings in the options.
func _on_text_changed() -> void:
	var editing: TextEditing = _session.text_editing
	if editing == null or editing.drawn == null:
		_canvas_area.text_overlay.hide_text()
		return
	_canvas_area.text_overlay.show_text(editing.drawn.image if editing.is_new() else null, editing.drawn.at,
		_session.document.get_palette().get_colors(), editing.drawn.box, editing.caret_rect)
	if _session.tools.active_tool.id == &"text":
		_tool_options.sync_values()


## Marching ants around the selection, or around the floating pixels.
func _update_selection_outline() -> void:
	_canvas_area.set_selection_outline(_session.outline_mask(), _session.outline_position())


func _on_symmetry_changed() -> void:
	_canvas_area.set_symmetry(_session.symmetry.mode, _session.symmetry.axis)


func _on_tool_changed(_tool: Tool) -> void:
	_update_brush_cursor()


func _update_brush_cursor() -> void:
	var tool: Tool = _session.tools.active_tool
	_canvas_area.set_brush_outline(tool.cursor_outline())


## Shows the guide of the stroke under way, if it has one.
func _update_gradient_guide() -> void:
	_canvas_area.set_gradient_guide(_session.tools.guide_points(), _session.tools.guide_is_radial())


func _on_pointer_pressed(pixel: Vector2i, button: MouseButton) -> void:
	_session.press(pixel, ink_for(button))


func _on_pointer_released(pixel: Vector2i, button: MouseButton) -> void:
	_session.release(pixel, ink_for(button))
