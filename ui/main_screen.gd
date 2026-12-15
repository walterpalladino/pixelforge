class_name MainScreen
extends Control
## The editor's one window: a menu bar over the left dock (toolbox and tool
## options), the canvas area and the right dock (layers). Menus: File (New, Open,
## Save, Save As, Import, the exports), Edit (undo, clipboard, selection fill), Image (canvas
## operations), Layer (layer operations), Palette (the palette editor), Select
## (selection and floating selection) and View (aspect correction, grids, tile mode).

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
	FileItem.EXPORT_GODOT: "Export for Godot",
}

enum FileItem { NEW, OPEN, SAVE, SAVE_AS, IMPORT, EXPORT, EXPORT_RGBA, EXPORT_LAYERS, EXPORT_ANIMATED_GIF,
	EXPORT_SPRITE_STRIP, EXPORT_SPRITE_GRID, EXPORT_GODOT }
enum ImageItem { RESIZE, FLIP_HORIZONTAL, FLIP_VERTICAL, ROTATE_CLOCKWISE, ROTATE_COUNTERCLOCKWISE, CROP }
enum EditItem { UNDO, REDO, CUT, COPY, PASTE, DELETE, FILL, REPLACE_INDEX, PREFERENCES }
enum BrushItem { MAKE, FLIP_HORIZONTAL, FLIP_VERTICAL, ROTATE_CLOCKWISE, ROTATE_COUNTERCLOCKWISE, DOUBLE, HALVE,
	BUILTIN }
enum SelectItem { ALL, NONE, INVERT, FLIP_HORIZONTAL, FLIP_VERTICAL, ROTATE_CLOCKWISE, ROTATE_COUNTERCLOCKWISE,
	COMMIT, CANCEL }
enum ViewItem { ASPECT_CORRECTION, PIXEL_GRID, CELL_GRID, TILE_MODE, PREVIEW }
enum HelpItem { ABOUT }
enum PaletteItem { EDIT, RAMP, IMPORT, EXPORT, FROM_IMAGE, BLEND }
enum LayerItem { NEW, DUPLICATE, DELETE, RENAME, MOVE_UP, MOVE_DOWN, MERGE_DOWN, FLATTEN, REFERENCE, CONVERT_TEXT,
	IMPORT_PICTURE }

## The cell grid sizes offered in the View menu, by item id; the last item is Custom.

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

var _canvas_area: CanvasArea = CanvasArea.new()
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
	# Only the app itself reads the user's preferences; tests keep the defaults.
	if get_tree().current_scene == self:
		AppSettings.load_file()
	apply_settings()
	_update_title()


## Puts AppSettings into effect.
func apply_settings() -> void:
	_canvas_area.pan_speed = AppSettings.pan_speed
	_canvas_area.grid.pixel_color = AppSettings.pixel_grid_color
	_canvas_area.grid.cell_size = AppSettings.cell_size
	_canvas_area.grid.cell_color = AppSettings.cell_color


## Tab would move the keyboard focus before _unhandled_key_input saw it: take it
## here for the cycling switch, unless text is being typed.
func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	# In text fields and dialogs keys keep their usual jobs (Tab moves the focus).
	if key == null or not _keys_reach_canvas():
		return
	# Typed text comes before every shortcut and tool key.
	if _session.is_editing_text() and handle_text_key(key):
		get_viewport().set_input_as_handled()
		return
	if Shortcuts.action_for(key) == Shortcuts.TOGGLE_CYCLING and handle_key(key):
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


## Runs the shortcut for a key press. Whether the key was used.
func handle_key(key: InputEventKey) -> bool:
	var action: StringName = Shortcuts.action_for(key)
	match action:
		Shortcuts.UNDO:
			_session.undo()
		Shortcuts.REDO:
			_session.redo()
		Shortcuts.CANCEL:
			if _session.tools.is_busy():
				_session.tools.cancel()
			else:
				_session.cancel_float()
		Shortcuts.NEW:
			run_file_item(FileItem.NEW)
		Shortcuts.OPEN:
			run_file_item(FileItem.OPEN)
		Shortcuts.SAVE:
			run_file_item(FileItem.SAVE)
		Shortcuts.SAVE_AS:
			run_file_item(FileItem.SAVE_AS)
		Shortcuts.SWAP_COLORS:
			_session.swap_colors()
		Shortcuts.TOGGLE_CYCLING:
			_clock.enabled = not _clock.enabled
		Shortcuts.SELECT_ALL:
			run_select_item(SelectItem.ALL)
		Shortcuts.DESELECT:
			run_select_item(SelectItem.NONE)
		Shortcuts.INVERT_SELECTION:
			run_select_item(SelectItem.INVERT)
		Shortcuts.CUT:
			run_edit_item(EditItem.CUT)
		Shortcuts.COPY:
			run_edit_item(EditItem.COPY)
		Shortcuts.PASTE:
			run_edit_item(EditItem.PASTE)
		Shortcuts.DELETE:
			run_edit_item(EditItem.DELETE)
		Shortcuts.MAKE_BRUSH:
			run_brush_item(BrushItem.MAKE)
		Shortcuts.COMMIT:
			if not _session.is_floating():
				return false
			run_select_item(SelectItem.COMMIT)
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
		FileItem.IMPORT:
			_confirm_discard(_import_dialog.popup_centered_ratio.bind(0.6))
		_:
			_export_kind = item
			_export_dialog.title = EXPORT_TITLES[item]
			_export_dialog.filters = export_filters(item)
			_export_dialog.current_file = export_base_name() + export_extension(item)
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
func finish_truecolor_import() -> String:
	var target: PictureImport.Target = _truecolor_dialog.get_options().target
	var problem: String = _truecolor_dialog.apply()
	if problem.is_empty():
		if target == PictureImport.Target.DOCUMENT:
			_export_name = _truecolor_dialog.picture_title()
		_report("\n\n".join(_session.open_warnings))
	_report(problem)
	return problem


func finish_import(path: String, all_frames: bool) -> String:
	var problem: String = _session.import_picture(path, all_frames)
	if problem.is_empty():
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
		ViewItem.TILE_MODE:
			set_tile_mode(not _session.tile_mode)
		ViewItem.PREVIEW:
			_preview.visible = not _preview.visible
			(find_child("PreviewLine", true, false) as Control).visible = _preview.visible
	_sync_view_menu()


## Strokes wrap and the canvas shows 3×3 copies, or neither.
func set_tile_mode(on: bool) -> void:
	_session.tile_mode = on
	_canvas_area.set_tile_mode(on)
	_sync_view_menu()


## Opens a file, reporting any problem. Returns it, or an empty string.
func open_path(path: String) -> String:
	var problem: String = _session.open(path)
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
	# Dialogs and menus are children, so they take the theme too.
	theme = AppTheme.named(AppTheme.DEFAULT)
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
	_file_menu.add_separator()
	_file_menu.add_item("Import Picture…", FileItem.IMPORT)
	_file_menu.add_item("Export Picture…", FileItem.EXPORT)
	_file_menu.add_item("Export Truecolour PNG…", FileItem.EXPORT_RGBA)
	_file_menu.add_item("Export Layers as PNG…", FileItem.EXPORT_LAYERS)
	_file_menu.add_item("Export Animated GIF…", FileItem.EXPORT_ANIMATED_GIF)
	_file_menu.add_item("Export Sprite Strip…", FileItem.EXPORT_SPRITE_STRIP)
	_file_menu.add_item("Export Sprite Grid…", FileItem.EXPORT_SPRITE_GRID)
	_file_menu.add_item("Export for Godot…", FileItem.EXPORT_GODOT)
	_file_menu.id_pressed.connect(_on_file_menu_id)
	_menu_bar.add_child(_file_menu)
	_build_edit_menu()
	_build_image_menu()
	_build_layer_menu()
	_build_palette_menu()
	_build_select_menu()
	_build_view_menu()
	_build_help_menu()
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
	_palette_editor.set_session(_session)
	_palette_editor.ramp_requested.connect(open_ramp_editor)
	add_child(_palette_editor)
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
	_import_dialog.filters = PictureFile.IMPORT_FILTERS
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
	var tips: PackedStringArray = ["Undo (%s)" % _shortcut_text(KEY_Z, false),
			"Redo (%s)" % _shortcut_text(KEY_Z, true),
			"Tile Mode: the picture repeats around itself"]
	for at: int in names.size():
		var button: Button = Button.new()
		button.name = names[at]
		button.icon = AppTheme.icon(icons[at])
		button.tooltip_text = tips[at]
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


## "Cmd+Z" on macOS, "Ctrl+Z" elsewhere; with Shift for `shift`.
static func _shortcut_text(key: Key, shift: bool) -> String:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.command_or_control_autoremap = true
	event.shift_pressed = shift
	return event.as_text_keycode()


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
	_palette_menu.add_item("Edit Palette…", PaletteItem.EDIT)
	_palette_menu.add_item("Ramp Editor…", PaletteItem.RAMP)
	_palette_menu.add_item("Palette Blend…", PaletteItem.BLEND)
	_palette_menu.add_separator()
	_palette_menu.add_item("Import Palette…", PaletteItem.IMPORT)
	_palette_menu.add_item("Export Palette…", PaletteItem.EXPORT)
	_palette_menu.add_item("Palette from Image…", PaletteItem.FROM_IMAGE)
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
	_layer_menu.add_item("New Layer", LayerItem.NEW)
	_layer_menu.add_item("Duplicate Layer", LayerItem.DUPLICATE)
	_layer_menu.add_item("Delete Layer", LayerItem.DELETE)
	_layer_menu.add_item("Rename Layer…", LayerItem.RENAME)
	_layer_menu.add_separator()
	_layer_menu.add_item("Move Up", LayerItem.MOVE_UP)
	_layer_menu.add_item("Move Down", LayerItem.MOVE_DOWN)
	_layer_menu.add_separator()
	_layer_menu.add_item("Merge Down", LayerItem.MERGE_DOWN)
	_layer_menu.add_item("Flatten Visible", LayerItem.FLATTEN)
	_layer_menu.add_separator()
	_layer_menu.add_item("Import Picture as Layer…", LayerItem.IMPORT_PICTURE)
	_layer_menu.add_item("Add Reference Image…", LayerItem.REFERENCE)
	_layer_menu.add_item("Convert Text to Pixel Layer", LayerItem.CONVERT_TEXT)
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
	_image_menu.add_item("Resize Canvas…", ImageItem.RESIZE)
	_image_menu.add_separator()
	_image_menu.add_item("Flip Horizontal", ImageItem.FLIP_HORIZONTAL)
	_image_menu.add_item("Flip Vertical", ImageItem.FLIP_VERTICAL)
	_image_menu.add_separator()
	_image_menu.add_item("Rotate 90° Clockwise", ImageItem.ROTATE_CLOCKWISE)
	_image_menu.add_item("Rotate 90° Counter-clockwise", ImageItem.ROTATE_COUNTERCLOCKWISE)
	_image_menu.add_separator()
	_image_menu.add_item("Crop to Selection", ImageItem.CROP)
	_image_menu.about_to_popup.connect(func() -> void:
		_image_menu.set_item_disabled(_image_menu.get_item_index(ImageItem.CROP),
			not _session.selection.has_selection() and not _session.is_floating()))
	_image_menu.id_pressed.connect(func(id: int) -> void: run_image_item(id as ImageItem))
	_menu_bar.add_child(_image_menu)


func _build_edit_menu() -> void:
	_edit_menu.name = "Edit"
	_edit_menu.add_item("Undo", EditItem.UNDO)
	_edit_menu.add_item("Redo", EditItem.REDO)
	_edit_menu.add_separator()
	_edit_menu.add_item("Cut", EditItem.CUT)
	_edit_menu.add_item("Copy", EditItem.COPY)
	_edit_menu.add_item("Paste", EditItem.PASTE)
	_edit_menu.add_item("Delete", EditItem.DELETE)
	_edit_menu.add_separator()
	_edit_menu.add_item("Fill Selection with Primary", EditItem.FILL)
	_edit_menu.add_item("Replace Secondary with Primary", EditItem.REPLACE_INDEX)
	_edit_menu.add_separator()
	_brush_menu.name = "Brush"
	_brush_menu.add_item("Make Brush from Selection", BrushItem.MAKE)
	_brush_menu.add_separator()
	_brush_menu.add_item("Flip Horizontal", BrushItem.FLIP_HORIZONTAL)
	_brush_menu.add_item("Flip Vertical", BrushItem.FLIP_VERTICAL)
	_brush_menu.add_item("Rotate 90° Clockwise", BrushItem.ROTATE_CLOCKWISE)
	_brush_menu.add_item("Rotate 90° Counter-clockwise", BrushItem.ROTATE_COUNTERCLOCKWISE)
	_brush_menu.add_item("Double Size", BrushItem.DOUBLE)
	_brush_menu.add_item("Halve Size", BrushItem.HALVE)
	_brush_menu.add_separator()
	_brush_menu.add_item("Use Built-in Brush", BrushItem.BUILTIN)
	_brush_menu.about_to_popup.connect(_sync_brush_menu)
	_brush_menu.id_pressed.connect(func(id: int) -> void: run_brush_item(id as BrushItem))
	_edit_menu.add_submenu_node_item("Brush", _brush_menu)
	_edit_menu.add_separator()
	_edit_menu.add_item("Preferences…", EditItem.PREFERENCES)
	_preferences_dialog.name = "Preferences"
	_preferences_dialog.previewed.connect(apply_settings)
	add_child(_preferences_dialog)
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
	_select_menu.add_item("Select All", SelectItem.ALL)
	_select_menu.add_item("Deselect", SelectItem.NONE)
	_select_menu.add_item("Invert Selection", SelectItem.INVERT)
	_select_menu.add_separator()
	_select_menu.add_item("Flip Horizontal", SelectItem.FLIP_HORIZONTAL)
	_select_menu.add_item("Flip Vertical", SelectItem.FLIP_VERTICAL)
	_select_menu.add_item("Rotate 90° Clockwise", SelectItem.ROTATE_CLOCKWISE)
	_select_menu.add_item("Rotate 90° Counter-clockwise", SelectItem.ROTATE_COUNTERCLOCKWISE)
	_select_menu.add_separator()
	_select_menu.add_item("Drop Floating Pixels", SelectItem.COMMIT)
	_select_menu.add_item("Cancel Floating Pixels", SelectItem.CANCEL)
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
	_view_menu.add_check_item("Aspect Correction", ViewItem.ASPECT_CORRECTION)
	_view_menu.add_separator()
	_view_menu.add_check_item("Pixel Grid", ViewItem.PIXEL_GRID)
	_view_menu.add_check_item("Cell Grid", ViewItem.CELL_GRID)
	_view_menu.add_separator()
	_view_menu.add_check_item("Tile Mode", ViewItem.TILE_MODE)
	_view_menu.add_separator()
	_view_menu.add_check_item("1× Preview", ViewItem.PREVIEW)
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


func _build_help_menu() -> void:
	_help_menu.name = "Help"
	_help_menu.add_item("About PixelForge…", HelpItem.ABOUT)
	_help_menu.id_pressed.connect(func(id: int) -> void: run_help_item(id as HelpItem))
	_menu_bar.add_child(_help_menu)
	_about_dialog.name = "About"
	_about_dialog.title = "About PixelForge"
	_about_dialog.dialog_text = about_text()
	add_child(_about_dialog)


func run_help_item(item: HelpItem) -> void:
	match item:
		HelpItem.ABOUT:
			_about_dialog.popup_centered()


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
	_shown_stack = _session.undo_stack
	_shown_stack.changed.connect(_sync_quick_actions)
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


func _on_dirty_changed(_dirty: bool) -> void:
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
