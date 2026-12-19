class_name EditorSession
extends RefCounted
## Everything the editor works on: the document, its undo stack, the active layer
## and the tools. The UI sends input here; nothing here knows about the UI.

signal document_changed
## Strict mode refused a write (M7-03), with the target's reason.
signal strict_refused(message: String)
signal active_layer_changed(layer: Layer)
signal tile_mode_changed(on: bool)
signal symmetry_changed
## The selection changed, or the floating selection moved, turned or ended.
signal selection_changed
## Text editing started, changed (typing, caret, options) or ended.
signal text_changed
## Something the user should hear about that came up inside a tool's stroke
## (which has no way to return it), such as a missing font.
signal problem_found(problem: String)

var document: Document:
	get:
		return _document
var undo_stack: UndoStack:
	get:
		return _undo_stack
var tools: ToolManager:
	get:
		return _tools
## Strict mode (M7-03): painting refuses writes that would break the target's
## rules. Kept for the session, whatever document is open; it does nothing without
## a target PixelForge knows.
var strict: bool = false
## The places breaking the document's retro target (M7-02), kept up to date.
var clashes: ClashTracker:
	get:
		return _clashes
## The attribute view shown over the canvas (M7-05), kept drawn.
var attributes: AttributeRenderer:
	get:
		return _attributes
## The flashing cells' second half (M7-07), kept drawn.
var flash: FlashRenderer:
	get:
		return _flash
## Strokes wrap around the canvas edges, for seamless tiles.
var tile_mode: bool = false:
	set(value):
		if value != tile_mode:
			tile_mode = value
			tile_mode_changed.emit(value)

## The brush Pencil and Line paint with, whose size Box and Ellipse use as line width.
var brush: BrushSettings:
	get:
		return _brush
## Mirrors what Pencil, Line, Eraser, Box, Ellipse and Fill paint. The axis starts
## in the middle of each document; change it with set_symmetry_*().
var symmetry: Symmetry:
	get:
		return _symmetry
## What tools may paint: null mask for everywhere. Not saved with the document.
var selection: Selection:
	get:
		return _selection
## What was last cut or copied. Kept when another document is opened.
var clipboard: Clipboard:
	get:
		return _clipboard
## The pixels being moved or pasted, or null.
var floating: FloatingSelection:
	get:
		return _float
## The text being typed, or null.
var text_editing: TextEditing:
	get:
		return _text
## What the last open() or import_picture() warned about: damaged parts, missing
## fonts, colours changed.
var open_warnings: PackedStringArray:
	get:
		return _open_warnings
## What the last export could not keep (transparency, Smooth cycling, …).
var export_warnings: PackedStringArray:
	get:
		return _export_warnings

## Bytes the undo steps of each document may use (Preferences).
var undo_budget: int = UndoStack.DEFAULT_BUDGET:
	set(value):
		undo_budget = value
		if _undo_stack != null:
			_undo_stack.budget = value

var _document: Document = null
var _undo_stack: UndoStack = null
var _tools: ToolManager = ToolManager.new()
var _clashes: ClashTracker = ClashTracker.new()
var _attributes: AttributeRenderer = AttributeRenderer.new()
## The Attribute tool's stroke (M7-08), while one is under way.
var _attribute_writer: ShownWriter = null
var _attribute_view: AttributeView = null
var _attribute_wanted: PackedInt32Array = PackedInt32Array()
var _attribute_cells_before: TargetCells = null
var _attribute_painted: Dictionary[Vector2i, bool] = {}
var _flash: FlashRenderer = FlashRenderer.new()
var _active_layer: Layer = null
var _brush: BrushSettings = BrushSettings.new()
var _symmetry: Symmetry = Symmetry.new()
var _selection: Selection = Selection.new()
## The conversion to a target begun and not finished yet (begin_target_conversion()).
var _converting: TargetConversion = null
var _clipboard: Clipboard = Clipboard.new()
var _float: FloatingSelection = null
var _text: TextEditing = null
var _text_tool: TextTool = TextTool.new()
var _open_warnings: PackedStringArray = PackedStringArray()
var _export_warnings: PackedStringArray = PackedStringArray()
## Per layer, the entries its pixels use (entry_usage()).
var _usage: Dictionary[Layer, PackedByteArray] = {}
## The palette's colours before the colour edit being shown live, or empty.
var _palette_edit_before: PackedColorArray = PackedColorArray()
## The edited range set and a copy from before a live range edit (dragging a
## bracket end), until commit_range_edit() makes it one undo step.
var _range_edit_set: CycleRangeSet = null
var _range_edit_before: CycleRangeSet = null


func _init(edited: Document) -> void:
	_tools.add(PencilTool.new(_brush))
	_tools.add(LineTool.new(_brush))
	_tools.add(BoxTool.new(_brush))
	_tools.add(EllipseTool.new(_brush))
	_tools.add(FillTool.new())
	_tools.add(EraserTool.new())
	_tools.add(EyedropperTool.new())
	_tools.add(SelectTool.new())
	_tools.add(MoveTool.new())
	_tools.add(_text_tool)
	_tools.add(AttributeTool.new())
	_selection.changed.connect(_on_selection_changed)
	set_document(edited)


## Starts working on another document, with a fresh undo history.
func set_document(edited: Document) -> void:
	_tools.cancel()
	# The old document goes away with whatever floats over it.
	_float = null
	_text = null
	_selection.clear()
	_palette_edit_before = PackedColorArray()
	_range_edit_set = null
	_range_edit_before = null
	if _document != null:
		_document.layers_changed.disconnect(_on_layers_changed)
		_document.size_changed.disconnect(_on_size_changed)
		_document.layers_changed.disconnect(_forget_usage)
		_document.size_changed.disconnect(_forget_usage_of_size)
		_document.layer_pixels_changed.disconnect(_forget_layer_usage)
	_usage.clear()
	_document = edited
	_undo_stack = UndoStack.new(edited)
	_undo_stack.budget = undo_budget
	_document.layers_changed.connect(_on_layers_changed)
	_document.size_changed.connect(_on_size_changed)
	_document.layers_changed.connect(_forget_usage)
	_document.size_changed.connect(_forget_usage_of_size)
	_document.layer_pixels_changed.connect(_forget_layer_usage)
	_active_layer = null
	_on_layers_changed()
	_clashes.set_document(edited)
	_attributes.set_document(edited)
	_flash.set_document(edited)
	_symmetry.axis = Vector2(edited.size) / 2.0
	_text_tool.refresh_fonts(edited)
	document_changed.emit()
	text_changed.emit()
	symmetry_changed.emit()


func set_symmetry_mode(mode: Symmetry.Mode) -> void:
	if mode != _symmetry.mode:
		_symmetry.mode = mode
		symmetry_changed.emit()


## Moves the axis, kept on the canvas and on whole or half pixels.
func set_symmetry_axis(axis: Vector2) -> void:
	var kept: Vector2 = axis.clamp(Vector2.ZERO, Vector2(_document.size))
	var before: Vector2 = _symmetry.axis
	_symmetry.axis = kept
	if _symmetry.axis != before:
		symmetry_changed.emit()


func centre_symmetry_axis() -> void:
	set_symmetry_axis(Vector2(_document.size) / 2.0)


## Starts a new document with one empty layer. `preset` may be null for a custom
## size; `palette` null gives the default greys.
func new_document(size: Vector2i, preset: CanvasPreset = null, palette: Palette = null) -> void:
	var made: Document = Document.create(size, palette)
	if preset != null:
		made.preset_id = preset.id
		made.pixel_aspect = preset.pixel_aspect
	made.mark_saved("")
	set_document(made)


## Starts a new document for a retro target (M7-01): the screen's size and pixel
## shape, the mode's palette, one empty layer. Returns what went wrong, or an
## empty string; on failure the current document stays.
func new_target_document(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> String:
	var profile: TargetProfile = TargetProfiles.find(profile_id)
	var made: Document = profile.make_document(mode_id, screen_id) if profile != null else null
	if made == null:
		return "PixelForge does not know that target."
	made.mark_saved("")
	set_document(made)
	return ""


## The current document's target, looked up; null for none or an unknown one.
func target_choice() -> TargetProfiles.Choice:
	return TargetProfiles.choice_of(_document)


## Makes the document follow a target (undoable); the canvas must already have
## the screen's size. Pixels and palettes stay: what does not suit the target is
## for the clash overlay and TargetCheck.problems(). Returns what went wrong, or
## an empty string.
func set_target(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> String:
	var profile: TargetProfile = TargetProfiles.find(profile_id)
	var mode: TargetMode = profile.get_mode(mode_id) if profile != null else null
	var screen: TargetScreen = mode.get_screen(screen_id) if mode != null else null
	if screen == null:
		return "PixelForge does not know that target."
	if _document.size != screen.size:
		return "%s is %d×%d: resize the canvas first." % [profile.describe(mode, screen), screen.size.x, screen.size.y]
	if profile_id != _document.target_profile or mode_id != _document.target_mode \
			or screen_id != _document.target_screen:
		_undo_stack.push(TargetCommand.new(_document, profile_id, mode_id, screen_id))
	return ""


## Converts the document to a target (M7-06) and makes it follow it, as one undo
## step: the picture as shown goes to full colour, is fitted to the screen as
## `fit` says, and the mode turns it into its palette under its rules (a ZX
## Spectrum cell takes the ink and paper that match its pixels best). The palette
## becomes the mode's (TargetMode.palette_for(): a free palette with more entries
## than the mode shows is chosen again for the picture). `flatten` makes one "Converted" layer of what shows (and
## keeps Reference layers); otherwise each converted pixel goes to the layer that
## shows it, pixels that do not show take the nearest colour, and pixels showing
## the background go to the lowest shown layer when they change. `dithering` lets
## the target's few colours stand for more by mixing them; with it, `prepare`
## readies the picture first (shrunk smoothly, contrast and saturation raised:
## PicturePrep), and the palette is chosen for the picture so prepared. Returns
## what went wrong.
func convert_to_target(profile_id: StringName, mode_id: StringName, screen_id: StringName,
		fit: TargetConvert.Fit, flatten: bool,
		dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE, prepare: bool = true) -> String:
	var conversion: TargetConversion = begin_target_conversion(profile_id, mode_id, screen_id, fit, flatten,
		dithering, prepare)
	if not conversion.problem.is_empty():
		return conversion.problem
	conversion.compute()
	return finish_target_conversion(conversion)


## The first step of convert_to_target() (see TargetConversion): checks and
## copies; its `problem` says why it cannot go on. Until it is finished (or
## dropped with drop_target_conversion()), the session is busy.
func begin_target_conversion(profile_id: StringName, mode_id: StringName, screen_id: StringName,
		fit: TargetConvert.Fit, flatten: bool,
		dithering: ColorMapper.Dithering = ColorMapper.Dithering.NONE, prepare: bool = true) -> TargetConversion:
	var conversion: TargetConversion = TargetConversion.new()
	if _busy():
		conversion.problem = PROBLEM_BUSY
		return conversion
	var profile: TargetProfile = TargetProfiles.find(profile_id)
	var mode: TargetMode = profile.get_mode(mode_id) if profile != null else null
	var screen: TargetScreen = mode.get_screen(screen_id) if mode != null else null
	if screen == null:
		conversion.problem = "PixelForge does not know that target."
		return conversion
	var layers: Array[Layer] = _document.get_layers()
	for at: int in range(layers.size() - 1, -1, -1):
		if layers[at].visible and layers[at].kind != Layer.Kind.REFERENCE:
			conversion.shown.append(at)
	if conversion.shown.is_empty():
		conversion.problem = "No layer is shown: there is nothing to convert."
		return conversion
	commit_palette_edit()
	conversion.document = _document
	conversion.profile_id = profile_id
	conversion.mode_id = mode_id
	conversion.screen_id = screen_id
	conversion.mode = mode
	conversion.screen = screen
	conversion.fit = fit
	conversion.flatten = flatten
	conversion.dithering = dithering
	conversion.preparing = prepare and dithering != ColorMapper.Dithering.NONE
	conversion.target_name = profile.describe(mode, screen)
	conversion.what = "Convert to %s" % conversion.target_name
	conversion.old_colors = _document.get_palette().get_colors()
	conversion.background_index = _document.background_index
	var background_color: Color = conversion.old_colors[_document.background_index] \
		if _document.background_index < conversion.old_colors.size() else Color.BLACK
	background_color.a = 1.0
	conversion.background_color = background_color
	# A picture of the screen's size is taken as the screen's pixels already.
	conversion.from_aspect = screen.pixel_aspect if _document.size == screen.size else _document.pixel_aspect
	conversion.start_palette = _document.get_palette().clone()
	conversion.picture = TargetConvert.shown_rgb(_document)
	_converting = conversion
	return conversion


## Whether a conversion was begun and not finished yet (the session is busy).
func is_converting() -> bool:
	return _converting != null


## Forgets a conversion that was begun without finishing it.
func drop_target_conversion(conversion: TargetConversion) -> void:
	if _converting == conversion:
		_converting = null


## The last step of convert_to_target(), after conversion.compute(): changes the
## document as one undo step. Returns what went wrong.
func finish_target_conversion(conversion: TargetConversion) -> String:
	if not conversion.problem.is_empty():
		return conversion.problem
	drop_target_conversion(conversion)
	if conversion.document != _document or not conversion.computed:
		return "The picture changed while it was being converted: it was left as it was."
	if _busy():
		return PROBLEM_BUSY
	var screen: TargetScreen = conversion.screen
	var size: Vector2i = screen.size
	var fit: TargetConvert.Fit = conversion.fit
	var what: String = conversion.what
	var shown: Array[int] = conversion.shown
	var table: PackedByteArray = conversion.table
	var background: int = conversion.background
	var converted: PackedByteArray = conversion.converted
	var palette: Palette = conversion.palette
	var new_colors: PackedColorArray = palette.get_colors()
	var layers: Array[Layer] = _document.get_layers()
	# Every layer fitted the same way, its pixels the nearest new entries.
	var clear: Color = IndexImage.encode(0, IndexImage.TRANSPARENT)
	var pictures: Array[Image] = []
	for layer: Layer in layers:
		var picture: Image = TargetConvert.fitted(layer.get_image(), size, fit, clear, false, conversion.from_aspect,
			screen.pixel_aspect)
		pictures.append(picture if layer.kind == Layer.Kind.REFERENCE else PaletteOps.remapped(picture, table))
	if not conversion.flatten:
		var data: Array[PackedByteArray] = []
		for picture: Image in pictures:
			data.append(picture.get_data())
		var lowest: int = shown[shown.size() - 1]
		for at: int in size.x * size.y:
			var index: int = converted[at * 2]
			var owner: int = -1
			for layer_at: int in shown:
				if data[layer_at][at * 2 + 1] != 0:
					owner = layer_at
					break
			if owner < 0:
				if index == background:
					continue
				owner = lowest
			data[owner][at * 2] = index
			data[owner][at * 2 + 1] = IndexImage.OPAQUE
		for at: int in pictures.size():
			pictures[at] = Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data[at])
	var preset_id: StringName = &""
	for preset: CanvasPreset in CanvasPreset.all():
		if preset.size == size and is_equal_approx(preset.pixel_aspect, screen.pixel_aspect):
			preset_id = preset.id
	var after: CanvasCommand.State = CanvasCommand.state_after(_document, pictures, screen.pixel_aspect, preset_id)
	after.size = size
	after.raw_size = size.x * size.y * 2
	var parts: Array[Command] = []
	var canvas: CanvasCommand = CanvasCommand.new(_document, after, what)
	canvas.apply()
	parts.append(canvas)
	var active: Layer = _active_layer
	if conversion.flatten:
		var made: Layer = _document.new_layer("Converted")
		made.set_image(Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, converted))
		var kept: Array[Layer] = [made]
		for layer: Layer in _document.get_layers():
			if layer.kind == Layer.Kind.REFERENCE:
				kept.append(layer)
		var layers_command: LayersCommand = LayersCommand.new(_document, kept, what, made, _active_layer)
		layers_command.apply()
		parts.append(layers_command)
		active = made
	var colours: PaletteCommand = PaletteCommand.new(_document, new_colors, what)
	colours.set_bit_depth(palette.bit_depth)
	colours.set_identity(palette.name, palette.locked)
	colours.set_indices(Vector3i(table[_document.primary_index], table[_document.secondary_index], background))
	colours.apply()
	parts.append(colours)
	var target: TargetCommand = TargetCommand.new(_document, conversion.profile_id, conversion.mode_id,
		conversion.screen_id)
	target.apply()
	parts.append(target)
	_undo_stack.record(CommandGroup.new(parts, what))
	_selection.clear()
	set_active_layer(active)
	return ""


## Whether the document can follow the target as it is: the screen's size, a
## palette that suits and no clashes. Otherwise it should be converted.
func suits_target(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> bool:
	var profile: TargetProfile = TargetProfiles.find(profile_id)
	var mode: TargetMode = profile.get_mode(mode_id) if profile != null else null
	var screen: TargetScreen = mode.get_screen(screen_id) if mode != null else null
	if screen == null or _document.size != screen.size:
		return false
	for palette_at: int in _document.palette_count():
		if not mode.palette_problems(_document.get_palette_at(palette_at)).is_empty():
			return false
	return TargetCheck.clashes(_document, mode).is_empty()


## The size of the cells that can flash in the document's target (M7-07), or
## Vector2i.ZERO when it has no flashing (or no target PixelForge knows).
func flash_cell() -> Vector2i:
	var choice: TargetProfiles.Choice = target_choice()
	return choice.mode.attribute_cell if choice != null and choice.mode.flash else Vector2i.ZERO


## What the document's target keeps per cell, as it works on it (a copy; null
## when the target keeps nothing per cell).
func target_cells() -> TargetCells:
	var choice: TargetProfiles.Choice = target_choice()
	return TargetCheck.cells_of(_document, choice.mode if choice != null else null)


## Whether the cell holding `pixel` flashes.
func is_flashing(pixel: Vector2i) -> bool:
	var cells: TargetCells = target_cells()
	return flash_cell() != Vector2i.ZERO and cells.flags_at(pixel) & TargetCells.FLAG_FLASH != 0


## Makes the cells `area` touches flash, or stop (undoable).
func set_flash(area: Rect2i, on: bool) -> String:
	if flash_cell() == Vector2i.ZERO:
		return "The document's target has no flashing cells."
	var cells: TargetCells = target_cells()
	var touched: Rect2i = cells.cells_in(area)
	if not touched.has_area():
		return ""
	for row: int in range(touched.position.y, touched.end.y):
		for column: int in range(touched.position.x, touched.end.x):
			var number: int = row * cells.grid.x + column
			var flags: int = cells.flags[number]
			cells.set_flags(number, flags | TargetCells.FLAG_FLASH if on else flags & ~TargetCells.FLAG_FLASH)
	var now: TargetCells = _document.target_cells
	if not cells.equals(now) and not (cells.is_empty() and now == null):
		_undo_stack.push(TargetCellsCommand.new(_document, cells, "Flash On" if on else "Flash Off"))
	return ""


## Image > Toggle Flash: the cells the selection touches flash, or stop when they
## all flash already.
func toggle_flash() -> String:
	if _busy():
		return PROBLEM_BUSY
	if not _selection.has_selection():
		return PROBLEM_NO_SELECTION
	var area: Rect2i = _selection.bounds()
	var all_on: bool = flash_cell() != Vector2i.ZERO
	if all_on:
		var cells: TargetCells = target_cells()
		var touched: Rect2i = cells.cells_in(area)
		all_on = touched.has_area()
		for row: int in range(touched.position.y, touched.end.y):
			for column: int in range(touched.position.x, touched.end.x):
				all_on = all_on and cells.flags[row * cells.grid.x + column] & TargetCells.FLAG_FLASH != 0
	return set_flash(area, not all_on)


## Stops following a target (undoable).
func clear_target() -> void:
	if _document.has_target():
		_undo_stack.push(TargetCommand.new(_document, &"", &"", &""))


## The guard for a stroke on `layer`: null unless strict mode is on and the
## document has a target PixelForge knows.
func strict_guard(layer: Layer) -> StrictGuard:
	var choice: TargetProfiles.Choice = target_choice()
	if not strict or choice == null:
		return null
	var guard: StrictGuard = StrictGuard.new(_document, layer, choice.mode)
	guard.refused.connect(strict_refused.emit)
	return guard


## Auto-fix (M7-04): fixes the places breaking the target, around the selection
## if there is one, else everywhere. Rules decide how (a cell keeps the colours
## most of its pixels show; the rest take the nearest kept colour). Each changed
## pixel is written to the layer that shows it; pixels showing the background are
## painted on the active layer (or the lowest shown one that can be painted).
## One undo step. Returns what went wrong, such as clashes left on layers that
## cannot be painted.
func fix_clashes() -> String:
	if _busy():
		return PROBLEM_BUSY
	var choice: TargetProfiles.Choice = target_choice()
	if choice == null:
		return "The document has no target PixelForge knows."
	var whole: Rect2i = Rect2i(Vector2i.ZERO, _document.size)
	var area: Rect2i = _selection.bounds() if _selection.has_selection() else whole
	if TargetCheck.clashes(_document, choice.mode, area).is_empty():
		return "Nothing to fix: no clashes."
	var before: PackedByteArray = TargetCheck.picture_of(_document).get_data()
	var after: PackedByteArray = TargetCheck.fixed_picture(_document, choice.mode, area).get_data()
	_write_shown(before, after, "Fix Clashes")
	var left: int = TargetCheck.clashes(_document, choice.mode, area).size()
	if left == 0:
		return ""
	return "%d %s could not be fixed: some pixels are on locked or text layers, or the target's rules cannot fix them." % [
		left, "clash" if left == 1 else "clashes"]


## Gives field number `field` of the shown attribute view's cell holding `pixel`
## the value `value` (M7-05), as the view decides (CellColorsView recolours the
## cell's pixels of that colour). Pixels go to the layers that show them, as in
## fix_clashes(). One undo step.
func set_attribute(pixel: Vector2i, field: int, value: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	var view: AttributeView = _attributes.get_view()
	if view == null:
		return "No attribute view is shown."
	if not Rect2i(Vector2i.ZERO, _document.size).has_point(pixel):
		return ""
	if not view.can_edit(field):
		return "This value cannot be changed here."
	var shown: AttributePicture = _attributes.shown()
	var before: PackedByteArray = shown.data.duplicate()
	if not view.set_value(shown, pixel, field, value):
		return ""
	var skipped: int = _write_shown(before, shown.data, "Change %s" % view.fields()[field].name, shown.cells)
	if skipped > 0:
		return PROBLEM_LOCKED_PIXELS
	return ""


const PROBLEM_LOCKED_PIXELS: String = "Some pixels are on locked or text layers and were left."
const PROBLEM_NO_ATTRIBUTES: String = "The document's target has no attributes to paint."


## The attribute view the Attribute tool paints with (M7-08): the view shown when
## it can change a value (M7-13: so the C64's Colour RAM view paints the colour
## RAM), else the first of the target mode's views that can, or null.
func paint_view() -> AttributeView:
	var choice: TargetProfiles.Choice = target_choice()
	if choice == null:
		return null
	var showing: AttributeView = _attributes.get_view()
	if showing != null and choice.mode.attribute_views.has(showing):
		for field: int in showing.fields().size():
			if showing.can_edit(field):
				return showing
	for view: AttributeView in choice.mode.attribute_views:
		for field: int in view.fields().size():
			if view.can_edit(field):
				return view
	return null


## Starts painting attributes (the Attribute tool): each cell paint_attributes()
## reaches takes `wanted`, one value per field of paint_view() (-1 leaves a field
## as it is), once per stroke. end_attributes() makes it one undo step.
func begin_attributes(wanted: PackedInt32Array) -> String:
	var view: AttributeView = paint_view()
	if view == null:
		return PROBLEM_NO_ATTRIBUTES
	_attribute_writer = ShownWriter.new(_document, _base_layer(_shown_layers()))
	_attribute_view = view
	_attribute_wanted = wanted.duplicate()
	_attribute_cells_before = _document.target_cells
	_attribute_painted.clear()
	return ""


## Paints the cell holding `pixel`, unless the stroke has painted it already.
func paint_attributes(pixel: Vector2i) -> void:
	if _attribute_writer == null or not Rect2i(Vector2i.ZERO, _document.size).has_point(pixel):
		return
	var place: Rect2i = _attribute_view.cell_rect(pixel, _document.size)
	if _attribute_painted.has(place.position):
		return
	_attribute_painted[place.position] = true
	var shown: AttributePicture = AttributePicture.of(_document, target_choice().mode)
	var before: PackedByteArray = shown.data.duplicate()
	if not _attribute_view.paint(shown, pixel, _attribute_wanted):
		return
	_attribute_writer.write(before, shown.data, place)
	if shown.cells != null:
		_document.set_target_cells(shown.cells)


## Ends the stroke as one undo step "Paint Attributes".
func end_attributes() -> void:
	if _attribute_writer == null:
		return
	var what: String = "Paint Attributes"
	var parts: Array[Command] = _attribute_writer.commands(what)
	var now: TargetCells = _document.target_cells
	if not (now == null and _attribute_cells_before == null or now != null and now.equals(_attribute_cells_before)):
		parts.append(TargetCellsCommand.between(_document, _attribute_cells_before, now, what))
	_record_parts(parts, what)
	var skipped: int = _attribute_writer.skipped
	_attribute_writer = null
	_attribute_view = null
	if skipped > 0:
		problem_found.emit(PROBLEM_LOCKED_PIXELS)


## Abandons the stroke, putting back the pixels and cells.
func cancel_attributes() -> void:
	if _attribute_writer == null:
		return
	_attribute_writer.revert()
	_document.set_target_cells(_attribute_cells_before)
	_attribute_writer = null
	_attribute_view = null


## The values of the cell holding `pixel` for the status bar: in the attribute
## view shown, else, with the Attribute tool chosen, in paint_view(); empty
## otherwise.
func describe_attributes(pixel: Vector2i) -> String:
	var view_shown: AttributeView = _attributes.get_view()
	if view_shown != null:
		var text: String = _attributes.describe(pixel)
		if view_shown.reports_usage and _active_layer != null:
			text += " · " + describe_entry_usage(_active_layer)
		return text
	var view: AttributeView = paint_view()
	if _tools.active_tool.id != &"attribute" or view == null \
			or not Rect2i(Vector2i.ZERO, _document.size).has_point(pixel):
		return ""
	return view.describe(AttributePicture.of(_document, target_choice().mode), pixel)


## Which palette entries `layer`'s opaque pixels use: 256 flags (1 = used).
## Kept until the layer's pixels change.
func entry_usage(layer: Layer) -> PackedByteArray:
	if not _usage.has(layer):
		_usage[layer] = PaletteOps.used_indices([layer.get_image()] as Array[Image])
	return _usage[layer]


## How many entries `layer` uses compared with the target mode's colours
## (M7-19), short for the status bar: "Sky: 23 of 32 entries, highest 30
## (5 planes)", or "Sky: 35 entries, 3 past the first 32". Without a target, the
## entries and the highest.
func describe_entry_usage(layer: Layer) -> String:
	var used: PackedByteArray = entry_usage(layer)
	var count: int = 0
	var highest: int = -1
	var choice: TargetProfiles.Choice = target_choice()
	var limit: int = choice.mode.colors if choice != null else Palette.MAX_SIZE
	var past: int = 0
	for index: int in used.size():
		if used[index] != 0:
			count += 1
			highest = index
			if index >= limit:
				past += 1
	if count == 0:
		return "%s: no pixels" % layer.name
	if past > 0:
		return "%s: %d entries, %d past the first %d" % [layer.name, count, past, limit]
	var planes: int = 1
	while 1 << planes <= highest:
		planes += 1
	if choice == null:
		return "%s: %d entries, highest %d" % [layer.name, count, highest]
	return "%s: %d of %d entries, highest %d (%d %s)" % [layer.name, count, limit, highest, planes,
		"plane" if planes == 1 else "planes"]


func _forget_usage() -> void:
	_usage.clear()


func _forget_usage_of_size(_size: Vector2i) -> void:
	_usage.clear()


func _forget_layer_usage(layer: Layer, _rect: Rect2i) -> void:
	_usage.erase(layer)


## The values of the cell holding `pixel` in paint_view() (empty without one).
func attributes_at(pixel: Vector2i) -> PackedInt32Array:
	var view: AttributeView = paint_view()
	if view == null or not Rect2i(Vector2i.ZERO, _document.size).has_point(pixel):
		return PackedInt32Array()
	return view.values(AttributePicture.of(_document, target_choice().mode), pixel)


## Writes the pixels that differ between two pictures as exported (RG8, see
## TargetCheck.picture_of()) to the layers that show them: each to the shown
## layer whose opaque pixel shows it, pixels showing the background to the active
## layer (or the lowest shown one that can be painted). One undo step `what`.
## Returns how many pixels could not be written (locked or text layers).
func _write_shown(before: PackedByteArray, after: PackedByteArray, what: String,
		cells: TargetCells = null) -> int:
	var writer: ShownWriter = ShownWriter.new(_document, _base_layer(_shown_layers()))
	writer.write(before, after, Rect2i(Vector2i.ZERO, _document.size))
	var parts: Array[Command] = writer.commands(what)
	var cells_command: TargetCellsCommand = _cells_command(cells, what)
	if cells_command != null:
		cells_command.apply()
		parts.append(cells_command)
	_record_parts(parts, what)
	return writer.skipped


## A command keeping `cells` for the document, or null when they are already kept
## (or none are given).
func _cells_command(cells: TargetCells, what: String) -> TargetCellsCommand:
	if cells == null:
		return null
	var now: TargetCells = _document.target_cells
	if cells.equals(now) or cells.is_empty() and now == null:
		return null
	return TargetCellsCommand.new(_document, cells, what)


func _record_parts(parts: Array[Command], what: String) -> void:
	if parts.size() == 1:
		_undo_stack.record(parts[0])
	elif parts.size() > 1:
		_undo_stack.record(CommandGroup.new(parts, what))


## The layers the exported picture shows, top first.
func _shown_layers() -> Array[Layer]:
	var shown: Array[Layer] = []
	for layer: Layer in _document.get_layers():
		if layer.visible and layer.kind != Layer.Kind.REFERENCE:
			shown.push_front(layer)
	return shown


## The layer pixels showing the background are painted on (auto-fix, attribute
## edits): the active layer if it shows and can be painted, else the lowest such
## layer. `shown` is top first.
func _base_layer(shown: Array[Layer]) -> Layer:
	if shown.has(_active_layer) and _active_layer.is_paintable() and not _active_layer.alpha_lock:
		return _active_layer
	for at: int in range(shown.size() - 1, -1, -1):
		if shown[at].is_paintable() and not shown[at].alpha_lock:
			return shown[at]
	return null


## Opens a .pforge file. Returns what went wrong, or an empty string; on failure
## the current document stays.
func open(path: String) -> String:
	var result: LoadResult = DocumentFile.read(path)
	if not result.is_ok():
		return result.error
	set_document(result.document)
	_open_warnings = result.warnings.duplicate()
	_open_warnings.append_array(missing_font_warnings())
	_open_warnings.append_array(TargetCheck.problems(result.document))
	return ""


## Takes over a document recovered from an autosave: unsaved (it differs from
## its file, if it has one), with no undo history to undo back to clean.
func recover(recovered: Document) -> void:
	recovered.mark_dirty()
	set_document(recovered)
	_open_warnings = missing_font_warnings()
	_undo_stack.clear()


## Imports a picture file (PNG, GIF, ILBM, BMP, PCX, JPG, WebP, TGA) as a new,
## untitled document; see PictureImport. Returns what went wrong, or an empty
## string; on failure the current document stays. `open_warnings` then holds what
## changed on the way in.
func import_picture(path: String, all_frames: bool = false) -> String:
	var outcome: PictureImport.Outcome = PictureImport.read(path, all_frames)
	if not outcome.error.is_empty():
		return outcome.error
	set_document(outcome.document)
	_open_warnings = PackedStringArray(outcome.warnings)
	return ""


## Puts a converted truecolour picture (PictureImport.convert_picture()) in a new,
## untitled document, or in a new layer above the active one (top-left corner,
## cut to the canvas). A layer may only add colours after the active palette's
## entries, which stay as they are, so existing pixels keep their colours; new
## layer and new colours are one undo step. Returns what went wrong, or "".
func place_conversion(conversion: PictureImport.Conversion, target: PictureImport.Target, title: String) -> String:
	var picture: IndexedPicture = conversion.picture
	if target == PictureImport.Target.DOCUMENT:
		var outcome: PictureImport.Outcome = PictureImport.from_contents(PictureContents.of_picture(picture), title)
		if not outcome.error.is_empty():
			return outcome.error
		set_document(outcome.document)
		_open_warnings = PackedStringArray(conversion.warnings + outcome.warnings)
		return ""
	var problem: String = _can_add()
	if not problem.is_empty():
		return problem
	var palette: Palette = _document.get_palette()
	var colors: PackedColorArray = picture.colors
	if colors.slice(0, palette.size()) != palette.get_colors().slice(0, mini(palette.size(), colors.size())) \
			or colors.size() > Palette.MAX_SIZE:
		return "A new layer can only add colours after the palette's own."
	if colors.size() > palette.size() and palette.locked:
		return "The palette is locked: map the picture to it instead."
	var layer: Layer = _document.new_layer(title if not title.is_empty() else next_layer_name())
	var placed: Image = IndexImage.create(_document.size)
	placed.blit_rect(picture.pixels, Rect2i(Vector2i.ZERO, picture.size), Vector2i.ZERO)
	layer.set_image(placed)
	var parts: Array[Command] = []
	if colors.size() > palette.size():
		parts.append(PaletteCommand.new(_document, colors, "Import Picture as Layer"))
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	layers.insert(at + 1 if at >= 0 else layers.size(), layer)
	parts.append(LayersCommand.new(_document, layers, "Import Picture as Layer", layer, _active_layer))
	_undo_stack.push(CommandGroup.new(parts, "Import Picture as Layer"))
	set_active_layer(layer)
	_open_warnings = PackedStringArray(conversion.warnings)
	if picture.size.x > _document.size.x or picture.size.y > _document.size.y:
		_open_warnings.append("The picture is bigger than the canvas: its right and bottom edges were cut off.")
	return ""


# Export: see PictureExport. Each returns what went wrong, or an empty string;
# `export_warnings` then holds what the file could not keep. Transparent pixels
# that a format cannot keep take `fill_index` (by default the document's background
# index; see export_fill_reason()). With a palette blend, `palette` picks baking it
# (PictureExport.BAKED) or one document palette (see export_blends()).

## An indexed picture (PNG, GIF, ILBM, BMP or PCX by extension) of the frame at
## `t`. ILBM keeps the cycle ranges when `cycling` and the layers allow it (see
## ilbm_problems()).
func export_picture(path: String, t: float, cycling: bool = true, fill_index: int = -1,
		palette: int = PictureExport.BAKED) -> String:
	_settle_for_export()
	return _finish_export(PictureExport.write_picture(_document, path, t, _fill(fill_index), cycling, palette))


## The formats of the document's target that write its mode (M7-09: the ZX
## Spectrum's .scr); empty without a known target.
func target_formats() -> Array[TargetExporter]:
	var choice: TargetProfiles.Choice = target_choice()
	if choice == null:
		return []
	return choice.profile.exporters_for(choice.mode.id)


## The target format export_target() writes `path` with: the one of `format_id`
## when its extension is the path's (or the path names none of the formats), else
## the first whose extension is the path's, else `format_id`'s or the first.
## Null without a format.
func target_format_for(path: String, format_id: StringName = &"") -> TargetExporter:
	var formats: Array[TargetExporter] = target_formats()
	if formats.is_empty():
		return null
	var extension: String = path.get_extension().to_lower()
	var chosen: TargetExporter = null
	var first_match: TargetExporter = null
	for candidate: TargetExporter in formats:
		if candidate.id == format_id:
			chosen = candidate
		if first_match == null and candidate.extension == extension:
			first_match = candidate
	if chosen != null and (chosen.extension == extension or first_match == null):
		return chosen
	if first_match != null:
		return first_match
	return formats[0]


## Whether two of the target's formats share an extension, so the export dialog
## must ask which one.
func target_formats_share_extension() -> bool:
	var seen: PackedStringArray = PackedStringArray()
	for format: TargetExporter in target_formats():
		if seen.has(format.extension):
			return true
		seen.append(format.extension)
	return false


## Writes the picture as exported in the target's own format, chosen by the file's
## extension (else the first). Formats sharing an extension (M7-27: Deluxe Paint
## IIe's PBM and Deluxe Paint II's ILBM, both .lbm) are told apart by `format_id`;
## without it the first of them is used. Refused while it breaks the target's
## limits.
func export_target(path: String, format_id: StringName = &"") -> String:
	_settle_for_export()
	_export_warnings = PackedStringArray()
	var format: TargetExporter = target_format_for(path, format_id)
	if format == null:
		return "The document's target has no file format of its own."
	var choice: TargetProfiles.Choice = target_choice()
	var mode: TargetMode = choice.mode
	var shown: AttributePicture = AttributePicture.of(_document, mode)
	shown.screen_id = choice.screen.id
	if format.keeps_cycling:
		# One set of ranges for the whole picture, as PictureExport's ILBM.
		var cycles: PictureExport.IlbmCycling = PictureExport.ilbm_cycling(_document)
		if cycles.problems.is_empty():
			shown.ranges = cycles.ranges
		else:
			for problem: String in cycles.problems:
				_export_warnings.append(problem + " The cycle ranges were left out.")
		shown.blended = PictureExport.blends(_document)
	elif _document.cycle_ranges.count() > 0:
		_export_warnings.append("%s keeps no colour cycling: the file has the active palette." % format.name)
	var problems: PackedStringArray = format.problems(shown, mode)
	if not problems.is_empty():
		return "\n".join(problems)
	_export_warnings.append_array(format.warnings(shown, mode))
	var error: String = PictureFile.save_bytes(format.write(shown, mode), path)
	if not error.is_empty():
		return error
	var companions: Dictionary[String, PackedByteArray] = format.companions(shown, mode)
	for extension: String in companions:
		error = PictureFile.save_bytes(companions[extension], path.get_basename() + "." + extension)
		if not error.is_empty():
			return error
	return ""


## The frame at `t` as an RGBA PNG.
func export_rgba_png(path: String, t: float) -> String:
	_settle_for_export()
	return _finish_export(PictureExport.write_rgba_png(_document, path, t))


## One RGBA PNG per Pixel and Text layer, named after `path`.
func export_layer_pngs(path: String, t: float) -> String:
	_settle_for_export()
	return _finish_export(PictureExport.write_layer_pngs(_document, path, t))


## The cycling loop as an animated GIF.
func export_animated_gif(path: String, fill_index: int = -1, palette: int = PictureExport.BAKED) -> String:
	_settle_for_export()
	return _finish_export(PictureExport.write_animated_gif(_document, path, _fill(fill_index), palette))


## The cycling loop as a PNG sprite strip or grid, with a JSON file beside it.
func export_sprite_sheet(path: String, grid: bool) -> String:
	_settle_for_export()
	return _finish_export(PictureExport.write_sprite_sheet(_document, path, grid))


## Assets for a Godot game (see GodotExport): the scene at `scene_path`, and
## beside it the index textures, palettes, materials, shader and cycling script,
## all named after the scene.
func export_godot(scene_path: String) -> String:
	_settle_for_export()
	return _finish_export(GodotExport.write(_document, scene_path.get_base_dir(), scene_path.get_file().get_basename(),
		LayerView.SHADER.code))


## Why an ILBM cannot keep the document's cycling; empty when it can.
func ilbm_problems() -> PackedStringArray:
	return PictureExport.ilbm_cycling(_document).problems


## Why a `format` file would fill transparent pixels with an index; "" when not.
func export_fill_reason(format: PictureFile.Format, palette: int = PictureExport.BAKED) -> String:
	_settle_for_export()
	return PictureExport.fill_reason(_document, format, palette)


## Whether indexed exports must bake the palette blend or pick one palette.
func export_blends() -> bool:
	return PictureExport.blends(_document)


func _fill(fill_index: int) -> int:
	return _document.background_index if fill_index < 0 else fill_index


func _settle_for_export() -> void:
	_tools.cancel()
	commit_float()
	commit_text()


func _finish_export(outcome: PictureExport.Outcome) -> String:
	_export_warnings = PackedStringArray(outcome.warnings)
	return outcome.error


## Saves to a .pforge file and makes the document clean. Returns what went wrong,
## or an empty string.
func save(path: String) -> String:
	_tools.cancel()
	commit_float()
	commit_text()
	var problem: String = DocumentFile.write(_document, path, Thumbnail.of(_document))
	if problem.is_empty():
		_document.mark_saved(path)
		_undo_stack.mark_saved()
	return problem


# Canvas operations: whole document, every layer (locks do not apply), one undo step each.

## Resizes the canvas; `anchor` per axis is -1, 0 or 1 (see CanvasOps.resized).
func resize_canvas(new_size: Vector2i, anchor: Vector2i) -> bool:
	if not Document.is_valid_size(new_size) or new_size == _document.size or _busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.resized(layer.get_image(), new_size, anchor))
	return _push_canvas(pictures, new_size, _document.pixel_aspect, "Resize Canvas")


## Stretches or shrinks every layer to `new_size` (Image > Scale Image), each new
## pixel copying the nearest old one. One undo step.
func scale_image(new_size: Vector2i) -> bool:
	if not Document.is_valid_size(new_size) or new_size == _document.size or _busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.scaled(layer.get_image(), new_size))
	return _push_canvas(pictures, new_size, _document.pixel_aspect, "Scale Image")


func flip_canvas(horizontal: bool) -> bool:
	if _busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.flipped(layer.get_image(), horizontal))
	var turn: Callable = func(grid: Image) -> void:
		if horizontal:
			grid.flip_x()
		else:
			grid.flip_y()
	return _push_canvas(pictures, _document.size, _document.pixel_aspect,
		"Flip Horizontal" if horizontal else "Flip Vertical", turn)


## Rotating swaps the axes, so the pixel aspect turns over too.
func rotate_canvas(clockwise: bool) -> bool:
	if _busy():
		return false
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(CanvasOps.rotated(layer.get_image(), clockwise))
	var turned: Vector2i = Vector2i(_document.size.y, _document.size.x)
	var turn: Callable = func(grid: Image) -> void:
		grid.rotate_90(CLOCKWISE if clockwise else COUNTERCLOCKWISE)
	return _push_canvas(pictures, turned, 1.0 / _document.pixel_aspect,
		"Rotate 90° Clockwise" if clockwise else "Rotate 90° Counter-clockwise", turn, true)


## `turn_cells` moves what the target keeps per cell (TargetCells) as the pixels
## move, given it as a picture of one pixel per cell (flips and rotations; a
## rotation swaps the axes: `rotates`); without it, or when cells do not tile the canvas
## exactly, they are cleared.
func _push_canvas(pictures: Array[Image], new_size: Vector2i, pixel_aspect: float, what: String,
		turn_cells: Callable = Callable(), rotates: bool = false) -> bool:
	# The preset no longer describes a canvas of another size.
	var preset: CanvasPreset = CanvasPreset.find(_document.preset_id)
	var preset_id: StringName = _document.preset_id if preset != null and preset.size == new_size else &""
	var after: CanvasCommand.State = CanvasCommand.state_after(_document, pictures, pixel_aspect, preset_id)
	after.size = new_size
	after.raw_size = new_size.x * new_size.y * 2
	var cells: TargetCells = _document.target_cells
	after.cells = null
	if turn_cells.is_valid() and cells != null:
		after.cells = cells.turned(_document.size, turn_cells, rotates)
	_undo_stack.push(CanvasCommand.new(_document, after, what))
	# The selection would no longer fit the pixels it was made on.
	_selection.clear()
	return true


## The layer tools paint on, or null if the document has none.
func get_active_layer() -> Layer:
	return _active_layer


func set_active_layer(layer: Layer) -> bool:
	if _document.index_of(layer) < 0:
		return false
	if layer != _active_layer:
		commit_float()
		commit_text()
		commit_range_edit()
		_active_layer = layer
		active_layer_changed.emit(layer)
	return true


func press(pixel: Vector2i, button: Tool.Ink) -> void:
	if not _tools.is_busy():
		var tool: Tool = _tools.tool_for_press()
		if _float != null and not tool.keeps_float():
			commit_float()
		if _text != null and tool != _text_tool:
			commit_text()
	_tools.press(self, pixel, button)


func drag(pixel: Vector2i) -> void:
	_tools.drag(pixel)


func release(pixel: Vector2i, button: Tool.Ink) -> void:
	_tools.release(pixel, button)


## Whether a step was undone. Not during a stroke. Undo while pixels float
## cancels the float.
func undo() -> bool:
	if _tools.is_busy():
		return false
	if _float != null:
		cancel_float()
		return true
	if _text != null:
		cancel_text()
		return true
	commit_palette_edit()
	commit_range_edit()
	var command: Command = _undo_stack.undo()
	if command is CanvasCommand:
		_selection.clear()
	var layers: LayersCommand = _layers_part(command)
	if layers != null:
		set_active_layer(layers.active_before)
	return command != null


## Whether a step was redone. Not during a stroke.
func redo() -> bool:
	if _busy():
		return false
	commit_palette_edit()
	commit_range_edit()
	var command: Command = _undo_stack.redo()
	if command is CanvasCommand:
		_selection.clear()
	var layers: LayersCommand = _layers_part(command)
	if layers != null:
		set_active_layer(layers.active_after)
	return command != null


## The layer-list change a command makes (alone or in a group), or null.
static func _layers_part(command: Command) -> LayersCommand:
	if command is LayersCommand:
		return command as LayersCommand
	if command is CommandGroup:
		return (command as CommandGroup).layers_command()
	return null


# Selection --------------------------------------------------------------------
# The selection is not saved, but each change to it is an undo step, so undo
# walks back through selections together with the pixel changes made with them.
# Each operation returns what stopped it, or "".

const PROBLEM_NO_SELECTION: String = "Nothing is selected."
const PROBLEM_ALPHA_LOCK: String = "Turn off alpha lock to move pixels."
const PROBLEM_EMPTY_CLIPBOARD: String = "There is nothing to paste."


## Replaces the selection (null or an empty mask for none) as one undo step.
func set_selection(mask: SelectionMask, what: String) -> String:
	if _busy():
		return PROBLEM_BUSY
	_change_selection(mask, what)
	return ""


func select_all() -> String:
	return set_selection(SelectionMask.full(_document.size), "Select All")


func deselect() -> String:
	return set_selection(null, "Deselect")


## Selects what was not selected. With nothing selected, selects everything.
func invert_selection() -> String:
	var current: SelectionMask = _selection.mask
	var inverted: SelectionMask = current.inverted() if current != null else SelectionMask.full(_document.size)
	return set_selection(inverted, "Invert Selection")


## Select by colour: the pixels of the active layer matching the one at `at`
## (see FloodFill.region), combined with the selection by `op`. One undo step.
## Called by the Select tool during its press, so it does not wait for strokes.
func select_by_color(at: Vector2i, contiguous: bool, tolerance: int, op: SelectionMask.Op) -> String:
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	commit_float()
	var size: Vector2i = _document.size
	var region: SelectionMask = SelectionMask.new(size)
	if _active_layer.has_point(at.x, at.y):
		region = SelectionMask.from_runs(size, FloodFill.region(_active_layer.get_image(), at, contiguous, tolerance))
	var current: SelectionMask = _selection.mask if _selection.has_selection() else SelectionMask.new(size)
	_change_selection(current.combined(region, op), "Select by Colour")
	return ""


func is_floating() -> bool:
	return _float != null


## Lifts the selected pixels of the active layer into a floating selection
## (with nothing selected, the whole layer). Called by the Move tool's press.
func lift_selection() -> String:
	if _float != null:
		return ""
	var problem: String = _float_problem()
	if not problem.is_empty():
		return problem
	var whole: bool = not _selection.has_selection()
	var mask: SelectionMask = SelectionMask.full(_document.size) if whole else _selection.mask
	_float = FloatingSelection.lift(_active_layer, mask, "Move")
	_float.selection_before = _selection.mask
	# Moving a whole layer leaves nothing selected.
	_float.select_after = not whole
	selection_changed.emit()
	return ""


## Moves the floating selection's top-left corner to `at`.
func move_float(at: Vector2i) -> void:
	if _float != null:
		_float.move_to(at)
		selection_changed.emit()


## Drops the floating pixels where they are, as one undo step; the selection
## follows them.
func commit_float() -> void:
	if _float == null:
		return
	var made: FloatingSelection = _float
	_float = null
	var pixels: PixelCommand = made.commit()
	var after: SelectionMask = made.placed_mask(_document.size) if made.select_after else made.selection_before
	_change_selection(after, made.label, pixels)
	selection_changed.emit()


## Puts the floating pixels back where they came from (or takes a paste away).
func cancel_float() -> void:
	if _float == null:
		return
	_float.cancel()
	_float = null
	selection_changed.emit()


## Copies the selected pixels of the active layer (or the floating ones).
func copy_selection() -> String:
	if _float != null:
		_clipboard.hold(_float.pixels, _float.mask, _float.position)
		return ""
	if _tools.is_busy():
		return PROBLEM_BUSY
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	if not _selection.has_selection():
		return PROBLEM_NO_SELECTION
	if _active_layer.kind == Layer.Kind.REFERENCE:
		return "A Reference layer holds no palette indices to copy."
	var bounds: Rect2i = _selection.bounds()
	_clipboard.hold(_active_layer.get_image().get_region(bounds), _selection.mask.region(bounds), bounds.position)
	return ""


## Copies the selected pixels and makes them transparent, as one undo step.
func cut_selection() -> String:
	var problem: String = copy_selection()
	if problem.is_empty():
		problem = _clear_selected("Cut")
	return problem


## Makes the selected pixels transparent, as one undo step.
func delete_selection() -> String:
	return _clear_selected("Delete")


## Floats the clipboard over the active layer, where it was copied from (moved
## inside the canvas when it would stick out), and selects the Move tool.
func paste() -> String:
	if _busy():
		return PROBLEM_BUSY
	if _clipboard.is_empty():
		return PROBLEM_EMPTY_CLIPBOARD
	var problem: String = _float_problem()
	if not problem.is_empty():
		return problem
	var room: Vector2i = (_document.size - _clipboard.pixels.get_size()).max(Vector2i.ZERO)
	var at: Vector2i = _clipboard.origin.clamp(Vector2i.ZERO, room)
	_float = FloatingSelection.paste(_active_layer, _clipboard.pixels, _clipboard.mask, at, "Paste")
	_float.selection_before = _selection.mask
	_tools.select(&"move")
	selection_changed.emit()
	return ""


## The clipboard in the active palette's colours, for other programs; null when
## the clipboard is empty.
func clipboard_image() -> Image:
	return _clipboard.to_rgba(_document.get_palette().get_colors())


## Fills the selected pixels with `index`, as one undo step. Locks apply.
func fill_selection(index: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	if not _selection.has_selection():
		return PROBLEM_NO_SELECTION
	return _paint_selected(_selection.bounds(), index, IndexImage.OPAQUE, -1, "Fill Selection")


## Gives every opaque pixel of index `from` the index `to`: inside the selection,
## or on the whole layer when nothing is selected. One undo step.
func replace_index(from: int, to: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	var area: Rect2i = _selection.bounds() if _selection.has_selection() else Rect2i(Vector2i.ZERO, _document.size)
	return _paint_selected(area, to, IndexImage.OPAQUE, from, "Replace Index")


## Mirrors the selected pixels within their rectangle, as one undo step (the
## floating pixels, if any, without one).
func flip_selection(horizontal: bool) -> String:
	return _transform_selection(_flip_float.bind(horizontal), "Flip Selection")


## Turns the selected pixels a quarter around their middle, as one undo step (the
## floating pixels, if any, without one).
func rotate_selection(clockwise: bool) -> String:
	return _transform_selection(_rotate_float.bind(clockwise), "Rotate Selection")


## Crops every layer to the selection's rectangle, as one undo step.
func crop_to_selection() -> String:
	if _busy():
		return PROBLEM_BUSY
	if not _selection.has_selection():
		return PROBLEM_NO_SELECTION
	var bounds: Rect2i = _selection.bounds()
	if not Document.is_valid_size(bounds.size):
		return "A document is at least %d×%d pixels; the selection is %d×%d." % [Document.MIN_SIDE,
			Document.MIN_SIDE, bounds.size.x, bounds.size.y]
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		pictures.append(layer.get_image().get_region(bounds))
	_push_canvas(pictures, bounds.size, _document.pixel_aspect, "Crop to Selection")
	return ""


## The outline to show with marching ants: the floating pixels' mask (at
## outline_position()) while pixels float, else the selection (at the origin).
func outline_mask() -> SelectionMask:
	return _float.mask if _float != null else _selection.mask


func outline_position() -> Vector2i:
	return _float.position if _float != null else Vector2i.ZERO


## Sets the selection and records the change (with pixels changed alongside, if
## any) as one undo step.
func _change_selection(mask: SelectionMask, what: String, pixels: PixelCommand = null) -> void:
	var before: SelectionMask = _selection.mask
	_selection.mask = mask
	var command: SelectionCommand = SelectionCommand.new(_selection, before, _selection.mask, what, pixels)
	if command.changes_anything():
		_undo_stack.record(command)


## Why the active layer's pixels cannot float, or "".
func _float_problem() -> String:
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	if not _active_layer.is_paintable():
		return "\"%s\" cannot be painted on." % _active_layer.name
	if _active_layer.alpha_lock:
		return PROBLEM_ALPHA_LOCK
	return ""


func _clear_selected(what: String) -> String:
	if _float != null:
		_float.clear_pixels()
		_float.label = what
		commit_float()
		return ""
	if _tools.is_busy():
		return PROBLEM_BUSY
	if not _selection.has_selection():
		return PROBLEM_NO_SELECTION
	return _paint_selected(_selection.bounds(), 0, IndexImage.TRANSPARENT, -1, what)


## Paints `area` of the active layer inside the selection (anywhere without one)
## through a stroke, so locks apply. `only` limits it to pixels of that index.
func _paint_selected(area: Rect2i, index: int, coverage: int, only: int, what: String) -> String:
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	if not _active_layer.is_paintable():
		return "\"%s\" cannot be painted on." % _active_layer.name
	var stroke: PixelStroke = PixelStroke.new(_active_layer)
	stroke.mask = _selection.mask
	stroke.guard = strict_guard(_active_layer)
	stroke.only_index = only
	stroke.paint_run(area, index, coverage)
	var command: PixelCommand = stroke.finish(what)
	if command != null:
		_undo_stack.record(command)
	return ""


## Applies `change` to the floating pixels; without a float, lifts the selection,
## applies it and commits at once as one undo step called `what`.
func _transform_selection(change: Callable, what: String) -> String:
	if _float != null:
		change.call()
		selection_changed.emit()
		return ""
	if _tools.is_busy():
		return PROBLEM_BUSY
	if not _selection.has_selection():
		return PROBLEM_NO_SELECTION
	var problem: String = lift_selection()
	if not problem.is_empty():
		return problem
	_float.label = what
	change.call()
	commit_float()
	return ""


func _flip_float(horizontal: bool) -> void:
	_float.flip(horizontal)


func _rotate_float(clockwise: bool) -> void:
	_float.rotate(clockwise)


# Custom brush -----------------------------------------------------------------
# The brush is a setting, not part of the document: making and changing it are
# not undo steps. Each operation returns what stopped it, or "".

const PROBLEM_NO_CUSTOM_BRUSH: String = "There is no custom brush yet: select something and make one."
## The tools that paint with the shared brush.
const BRUSH_TOOLS: Array[StringName] = [&"pencil", &"line", &"box", &"ellipse"]


## Captures the selected pixels of the active layer (or the floating ones),
## transparent pixels included as holes, as the custom brush, and paints with it:
## the brush takes the Custom shape and the Pencil is chosen unless the active
## tool already uses the brush.
func make_brush() -> String:
	var stamp: BrushStamp = null
	if _float != null:
		stamp = BrushStamp.from_selection(_float.pixels, _float.mask)
	else:
		if _tools.is_busy():
			return PROBLEM_BUSY
		if _active_layer == null:
			return PROBLEM_NO_LAYER
		if not _selection.has_selection():
			return PROBLEM_NO_SELECTION
		if _active_layer.kind == Layer.Kind.REFERENCE:
			return "A Reference layer holds no palette indices to make a brush from."
		var bounds: Rect2i = _selection.bounds()
		stamp = BrushStamp.from_selection(_active_layer.get_image().get_region(bounds), _selection.mask.region(bounds))
	if stamp == null:
		return "The selection has no opaque pixels to make a brush from."
	_brush.custom = stamp
	_brush.shape = Brush.Shape.CUSTOM
	if not BRUSH_TOOLS.has(_tools.active_tool.id):
		_tools.select(&"pencil")
	return ""


func flip_brush(horizontal: bool) -> String:
	return _change_brush(_brush.custom.flipped(horizontal) if _brush.custom != null else null)


func rotate_brush(clockwise: bool) -> String:
	return _change_brush(_brush.custom.rotated(clockwise) if _brush.custom != null else null)


func double_brush() -> String:
	if _brush.custom != null and _brush.custom.doubled() == _brush.custom:
		return "The brush cannot grow past %d pixels." % BrushStamp.MAX_SIDE
	return _change_brush(_brush.custom.doubled() if _brush.custom != null else null)


func halve_brush() -> String:
	return _change_brush(_brush.custom.halved() if _brush.custom != null else null)


## Goes back to a built-in shape (square); the custom brush is kept for later.
func use_builtin_brush() -> void:
	if _brush.shape == Brush.Shape.CUSTOM:
		_brush.shape = Brush.Shape.SQUARE


func _change_brush(changed: BrushStamp) -> String:
	if changed == null:
		return PROBLEM_NO_CUSTOM_BRUSH
	if _tools.is_busy():
		return PROBLEM_BUSY
	_brush.custom = changed
	_brush.shape = Brush.Shape.CUSTOM
	return ""


# Text -------------------------------------------------------------------------
# The Text tool starts an edit; typing goes here until commit_text() (Enter) or
# cancel_text() (Esc). Every other operation commits it first.

## Starts typing at `pixel` with the Text tool's settings, in the button's index
## (the outline in the other). On the active Text layer's text, edits that text
## instead. Returns a warning (a missing font) or "".
func begin_text(pixel: Vector2i, button: Tool.Ink) -> String:
	commit_text()
	var problem: String = ""
	var editing: TextEditing = TextEditing.new()
	var layer: Layer = _active_layer
	if layer != null and layer.kind == Layer.Kind.TEXT and layer.text_style != null and not layer.locked \
			and text_box(layer.text_style).has_point(pixel):
		editing.layer = layer
		editing.style = layer.text_style.clone()
		editing.style_before = layer.text_style.clone()
		editing.picture_before = layer.get_image().duplicate() as Image
		editing.caret = editing.style.text.length()
		if not FontLibrary.is_available(editing.style, _document):
			problem = "The font \"%s\" is missing here; the text is drawn with the pixel font." \
				% FontLibrary.label_of(editing.style, _document)
			editing.style.use_default_font()
		_text_tool.take_from(editing.style)
	else:
		editing.style = TextStyle.new()
		_text_tool.apply_to(editing.style)
		editing.style.position = pixel
		editing.style.index = Tool.index_for(_document, button)
		editing.style.outline_index = Tool.other_index_for(_document, button)
		editing.output = _text_tool.output
	_text = editing
	_draw_text()
	if not problem.is_empty():
		problem_found.emit(problem)
	return problem


func is_editing_text() -> bool:
	return _text != null


## Types `typed` at the caret.
func type_text(typed: String) -> void:
	if _text == null or typed.is_empty():
		return
	var text: String = _text.style.text
	_text.style.text = text.left(_text.caret) + typed + text.substr(_text.caret)
	_text.caret += typed.length()
	_draw_text()


## Removes the character before the caret (backwards) or after it.
func erase_text(backwards: bool) -> void:
	if _text == null:
		return
	var text: String = _text.style.text
	if backwards and _text.caret > 0:
		_text.style.text = text.left(_text.caret - 1) + text.substr(_text.caret)
		_text.caret -= 1
	elif not backwards and _text.caret < text.length():
		_text.style.text = text.left(_text.caret) + text.substr(_text.caret + 1)
	_draw_text()


## Moves the caret by `steps` characters.
func move_text_caret(steps: int) -> void:
	if _text != null:
		_text.caret = clampi(_text.caret + steps, 0, _text.style.text.length())
		_draw_text()


## Moves the caret to the start or end of its line.
func move_text_caret_to_line_edge(to_end: bool) -> void:
	if _text == null:
		return
	var text: String = _text.style.text
	if to_end:
		var found: int = text.find("\n", _text.caret)
		_text.caret = found if found >= 0 else text.length()
	else:
		_text.caret = text.rfind("\n", _text.caret - 1) + 1 if _text.caret > 0 else 0
	_draw_text()


## Takes the Text tool's font, size, spacing, outline and output into the text
## being typed (its string, place and indices stay).
func apply_text_options() -> void:
	if _text == null:
		return
	_text_tool.apply_to(_text.style)
	if _text.is_new():
		_text.output = _text_tool.output
	_draw_text()


## Ends typing: rasterized into the active layer, made a Text layer, or the
## edited Text layer changed, as one undo step. Returns what stopped it, or "".
func commit_text() -> String:
	if _text == null:
		return ""
	var editing: TextEditing = _text
	_text = null
	var problem: String = ""
	if not editing.is_new():
		# The layer already shows the new text: put the old back, then push.
		var after: Image = editing.layer.get_image().duplicate() as Image
		editing.layer.set_image(editing.picture_before)
		var command: TextLayerCommand = TextLayerCommand.new(editing.layer, Layer.Kind.TEXT, editing.style_before,
			editing.picture_before, Layer.Kind.TEXT, editing.style, after, "Edit Text")
		if command.changes_anything():
			_undo_stack.push(command)
	elif editing.drawn != null and editing.drawn.image != null:
		if editing.output == TextTool.Output.TEXT_LAYER:
			problem = _add_text_layer(editing)
		else:
			problem = _rasterize_text(editing)
	text_changed.emit()
	return problem


## Drops the text being typed; an edited Text layer gets its old text back.
func cancel_text() -> void:
	if _text == null:
		return
	if not _text.is_new():
		_text.layer.set_image(_text.picture_before)
	_text = null
	text_changed.emit()


## Turns the active Text layer into a Pixel layer with the same pixels. One undo step.
func convert_text_layer() -> String:
	if _busy():
		return PROBLEM_BUSY
	var layer: Layer = _active_layer
	if layer == null or layer.kind != Layer.Kind.TEXT:
		return "The active layer is not a Text layer."
	var picture: Image = layer.get_image()
	_undo_stack.push(TextLayerCommand.new(layer, Layer.Kind.TEXT, layer.text_style, picture,
		Layer.Kind.PIXEL, null, picture, "Convert to Pixel Layer"))
	return ""


## Reads a font file (see FontImport) into the document and chooses it in the
## Text tool. `cell` is for image-grid fonts. Returns what went wrong, or "".
func load_font(path: String, cell: Vector2i = Vector2i(8, 8)) -> String:
	var outcome: FontImport.Outcome = FontImport.read(path, cell)
	if not outcome.error.is_empty():
		return outcome.error
	var style: TextStyle = TextStyle.new()
	style.source = TextStyle.Source.EMBEDDED
	style.font_id = outcome.font.id
	var known: EmbeddedFont = _document.get_font(outcome.font.id)
	_document.add_font(outcome.font)
	if not FontLibrary.is_available(style, _document):
		if known == null:
			_document.remove_font(outcome.font.id)
		return "%s could not be used as a font." % path.get_file()
	_text_tool.refresh_fonts(_document)
	_text_tool.select_font(TextStyle.Source.EMBEDDED, outcome.font.id)
	apply_text_options()
	return ""


## One warning per Text layer whose font cannot be found here (its pixels stay).
func missing_font_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = PackedStringArray()
	for layer: Layer in _document.get_layers():
		if layer.kind == Layer.Kind.TEXT and layer.text_style != null \
				and not FontLibrary.is_available(layer.text_style, _document):
			warnings.append("The font \"%s\" of the Text layer \"%s\" is missing; the layer keeps its pixels and uses the pixel font when its text is edited."
				% [FontLibrary.label_of(layer.text_style, _document), layer.name])
	return warnings


## The box a style's text takes, in document pixels (drawn with the pixel font
## when its own is missing).
func text_box(style: TextStyle) -> Rect2i:
	return TextRasterizer.draw(style, _font_or_default(style)).box


func _font_or_default(style: TextStyle) -> TextFont:
	var font: TextFont = FontLibrary.font_for(style, _document)
	if font != null:
		return font
	var fallback: TextStyle = style.clone()
	fallback.use_default_font()
	return FontLibrary.font_for(fallback, _document)


## Draws the text being typed: on the edited layer, or for the overlay.
func _draw_text() -> void:
	var font: TextFont = FontLibrary.font_for(_text.style, _document)
	if font == null:
		_text.style.use_default_font()
		font = FontLibrary.font_for(_text.style, _document)
	_text.drawn = TextRasterizer.draw(_text.style, font)
	_text.caret_rect = TextRasterizer.caret(_text.style, font, _text.caret)
	if not _text.is_new():
		_text.layer.set_image(_text_picture(_text.drawn))
	text_changed.emit()


## A whole-canvas picture holding only the drawn text.
func _text_picture(drawn: TextRasterizer.Result) -> Image:
	var picture: Image = IndexImage.create(_document.size)
	if drawn.image != null:
		var source: Rect2i = Rect2i(-drawn.at, _document.size).intersection(
			Rect2i(Vector2i.ZERO, drawn.image.get_size()))
		if source.has_area():
			picture.blit_rect(drawn.image, source, source.position + drawn.at)
	return picture


func _rasterize_text(editing: TextEditing) -> String:
	var layer: Layer = _active_layer
	if layer == null:
		return PROBLEM_NO_LAYER
	if not layer.is_paintable():
		# Keep what was typed rather than lose it.
		var problem: String = _add_text_layer(editing)
		return problem if not problem.is_empty() else \
			"\"%s\" cannot be painted on, so the text became a Text layer." % layer.name
	var stroke: PixelStroke = PixelStroke.new(layer)
	stroke.mask = _selection.mask
	stroke.guard = strict_guard(layer)
	var image: Image = editing.drawn.image
	var data: PackedByteArray = image.get_data()
	for y: int in image.get_height():
		for x: int in image.get_width():
			var at: int = (y * image.get_width() + x) * 2
			if data[at + 1] != IndexImage.TRANSPARENT:
				stroke.plot(editing.drawn.at + Vector2i(x, y), data[at])
	var command: PixelCommand = stroke.finish("Text")
	if command != null:
		_undo_stack.record(command)
	return ""


func _add_text_layer(editing: TextEditing) -> String:
	if _document.is_full():
		return PROBLEM_FULL
	var first_line: String = editing.style.text.get_slice("\n", 0).strip_edges()
	var layer: Layer = _document.new_layer("Text: %s" % first_line.left(20), Layer.Kind.TEXT)
	layer.text_style = editing.style.clone()
	layer.set_image(_text_picture(editing.drawn))
	_insert_above_active(layer, "Add Text Layer")
	return ""


# Layer operations: each is one undo step and returns what stopped it, or "".

const PROBLEM_BUSY: String = "Finish the stroke first."
const PROBLEM_FULL: String = "A document holds at most 32 layers."
const PROBLEM_LAST: String = "A document needs at least one layer."
const PROBLEM_NO_LAYER: String = "There is no layer selected."


## Adds an empty pixel layer above the active one and makes it active.
func add_layer() -> String:
	var problem: String = _can_add()
	if not problem.is_empty():
		return problem
	return _insert_above_active(_document.new_layer(next_layer_name()), "New Layer")


## Adds a copy of the active layer above it and makes the copy active.
func duplicate_layer() -> String:
	var problem: String = _can_add()
	if problem.is_empty() and _active_layer == null:
		problem = PROBLEM_NO_LAYER
	if not problem.is_empty():
		return problem
	var copy: Layer = _active_layer.clone()
	copy.name = "%s copy" % _active_layer.name
	return _insert_above_active(copy, "Duplicate Layer")


## Adds a Reference layer showing a truecolour picture, above the active layer.
func add_reference_layer(picture: Image, layer_name: String) -> String:
	var problem: String = _can_add()
	if not problem.is_empty():
		return problem
	if picture == null or picture.is_empty():
		return "The picture could not be read."
	var shown: Image = picture.duplicate() as Image
	shown.convert(Image.FORMAT_RGBA8)
	var layer: Layer = _document.new_layer(layer_name, Layer.Kind.REFERENCE)
	layer.reference_image = shown
	return _insert_above_active(layer, "Add Reference Layer")


## Deletes the active layer; the one below it becomes active.
func delete_layer() -> String:
	if _busy():
		return PROBLEM_BUSY
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	if _document.layer_count() <= 1:
		return PROBLEM_LAST
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	layers.remove_at(at)
	_push_layers(layers, "Delete Layer", layers[maxi(0, at - 1)])
	return ""


## Moves the layer at `from` to `to` (0 is the bottom).
func move_layer(from: int, to: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	var count: int = _document.layer_count()
	if from < 0 or from >= count or to < 0 or to >= count or from == to:
		return "The layer cannot move there."
	var layers: Array[Layer] = _document.get_layers()
	var layer: Layer = layers[from]
	layers.remove_at(from)
	layers.insert(to, layer)
	_push_layers(layers, "Move Layer", _active_layer)
	return ""


## Puts the active layer's opaque pixels onto the layer below and removes it.
## Both must be visible, unlocked pixel layers.
func merge_down() -> String:
	if _busy():
		return PROBLEM_BUSY
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	if at == 0:
		return "There is no layer below to merge into."
	var upper: Layer = layers[at]
	var lower: Layer = layers[at - 1]
	var problem: String = _merge_problem([lower, upper])
	if not problem.is_empty():
		return problem
	var merged: Image = Composite.over(lower.get_image(), upper.get_image())
	layers.remove_at(at)
	var command: LayersCommand = LayersCommand.new(_document, layers, "Merge Down", lower, _active_layer)
	command.change_picture(lower, merged)
	_undo_stack.push(command)
	set_active_layer(lower)
	return ""


## Merges every visible pixel layer into the lowest of them. Hidden layers and
## Reference layers stay as they are.
func flatten_visible() -> String:
	if _busy():
		return PROBLEM_BUSY
	var merged_layers: Array[Layer] = []
	for layer: Layer in _document.get_layers():
		if layer.visible and layer.kind == Layer.Kind.PIXEL:
			merged_layers.append(layer)
	if merged_layers.size() < 2:
		return "Flattening needs two or more visible pixel layers."
	var problem: String = _merge_problem(merged_layers)
	if not problem.is_empty():
		return problem
	var pictures: Array[Image] = []
	for layer: Layer in merged_layers:
		pictures.append(layer.get_image())
	var bottom: Layer = merged_layers[0]
	var layers: Array[Layer] = []
	for layer: Layer in _document.get_layers():
		if layer == bottom or not merged_layers.has(layer):
			layers.append(layer)
	var command: LayersCommand = LayersCommand.new(_document, layers, "Flatten Visible", bottom, _active_layer)
	command.change_picture(bottom, Composite.flatten(pictures))
	_undo_stack.push(command)
	set_active_layer(bottom)
	return ""


func rename_layer(layer: Layer, new_name: String) -> String:
	var wanted: String = new_name.strip_edges()
	if wanted.is_empty():
		return "A layer needs a name."
	if _document.index_of(layer) < 0:
		return PROBLEM_NO_LAYER
	if wanted != layer.name:
		_undo_stack.push(RenameLayerCommand.new(layer, wanted))
	return ""


## Shows only `layer`; if it already is the only visible layer, shows them all.
## Visibility is not an undo step.
func solo_layer(layer: Layer) -> void:
	var alone: bool = layer.visible
	for other: Layer in _document.get_layers():
		if other != layer and other.visible:
			alone = false
	for other: Layer in _document.get_layers():
		other.visible = alone or other == layer


# Palette operations on the active palette: each is one undo step and returns
# what stopped it, or "". "remap" makes pixels follow their colour to its new
# entry, so the picture looks the same; without it pixels keep their index.

const PROBLEM_LOCKED: String = "The palette is locked."


## Makes entry `index` the background colour: what clear pixels show in exports
## and limit checks, and the C64 multicolour picture's shared colour ($D021).
## One undo step; the palette may be locked.
func set_background(index: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	if index < 0 or index >= _document.get_palette().size():
		return "Entry %d is not in the palette." % index
	if index == _document.background_index:
		return ""
	var change: PaletteCommand = PaletteCommand.new(_document, _document.get_palette().get_colors(), "Set Background")
	change.set_indices(Vector3i(_document.primary_index, _document.secondary_index, index))
	_undo_stack.push(change)
	return ""


## Shows a new colour for an entry at once, without an undo step yet: for colour
## pickers that change continuously. commit_palette_edit() makes the undo step.
func preview_palette_color(index: int, color: Color) -> String:
	var palette: Palette = _document.get_palette()
	if palette.locked:
		return PROBLEM_LOCKED
	if index < 0 or index >= palette.size():
		return "There is no entry %d." % index
	var problem: String = _derived_problem(index, index)
	if not problem.is_empty():
		return problem
	if _palette_edit_before.is_empty():
		_palette_edit_before = palette.get_colors()
	palette.set_color(index, color)
	var made: PackedColorArray = with_derived(palette.get_colors())
	if made != palette.get_colors():
		palette.set_colors(made)
	return ""


## The entry the target's machine makes entry `index` from (M7-17: Extra
## Half-Brite shows entry 8 at half brightness as 40), or -1: entries made from
## others cannot be edited and follow their sources.
func derived_source(index: int) -> int:
	var choice: TargetProfiles.Choice = target_choice()
	if choice == null or index < 0 or index >= _document.get_palette().size():
		return -1
	return choice.mode.derived_from(index)


## `colors` with the entries the target makes from others made again (same size).
func with_derived(colors: PackedColorArray) -> PackedColorArray:
	var choice: TargetProfiles.Choice = target_choice()
	if choice == null or choice.mode.fixed_palette != null:
		return colors
	var made: PackedColorArray = choice.mode.derive(colors.slice(0, choice.mode.colors))
	var result: PackedColorArray = colors.duplicate()
	for at: int in mini(made.size(), result.size()):
		result[at] = made[at]
	return result


## Why entries `first` to `last` cannot be edited, when the target makes one of
## them from another; empty otherwise.
func _derived_problem(first: int, last: int) -> String:
	for index: int in range(mini(first, last), maxi(first, last) + 1):
		var source: int = derived_source(index)
		if source >= 0:
			return "Entry %d is made from entry %d by the machine: change entry %d instead." % [index, source, source]
	return ""


## Turns the live colour edits since the last commit into one undo step.
func commit_palette_edit() -> void:
	if _palette_edit_before.is_empty():
		return
	var before: PackedColorArray = _palette_edit_before
	_palette_edit_before = PackedColorArray()
	var command: PaletteCommand = PaletteCommand.new(_document, _document.get_palette().get_colors(),
		"Edit Colour", before)
	if command.changes_anything():
		_undo_stack.record(command)


## Sets one entry's colour as one undo step (snapped to the bit depth).
func set_palette_color(index: int, color: Color) -> String:
	var problem: String = preview_palette_color(index, color)
	commit_palette_edit()
	return problem


func move_palette_entry(from: int, to: int, remap: bool) -> String:
	return _reorder_palette(PaletteOps.moved(_document.get_palette().size(), from, to), remap,
		"Move Colour" if remap else "Move Colour (Pixels Stay)")


func swap_palette_entries(a: int, b: int, remap: bool) -> String:
	return _reorder_palette(PaletteOps.swapped(_document.get_palette().size(), a, b), remap,
		"Swap Colours" if remap else "Swap Colours (Pixels Stay)")


## Sorts entries `first` to `last`; pixels follow their colours.
func sort_palette(first: int, last: int, key: PaletteOps.SortKey) -> String:
	var colors: PackedColorArray = _document.get_palette().get_colors()
	# Entries the target makes from others are left out: they follow their sources.
	var low: int = mini(first, last)
	var high: int = maxi(first, last)
	while high > low and derived_source(high) >= 0:
		high -= 1
	return _reorder_palette(PaletteOps.sorted(colors, low, high, key), true,
		"Sort by Hue" if key == PaletteOps.SortKey.HUE else "Sort by Luminance")


## The entries between `first` and `last` become a gradient between their colours.
func spread_palette_gradient(first: int, last: int, in_oklab: bool) -> String:
	var palette: Palette = _document.get_palette()
	var problem: String = _palette_problem()
	if problem.is_empty() and absi(last - first) < 2:
		problem = "A gradient needs at least one entry between its two ends."
	if problem.is_empty():
		problem = _derived_problem(first, last)
	if not problem.is_empty():
		return problem
	var spread: PackedColorArray = _snapped(PaletteOps.gradient(palette.get_colors(), first, last, in_oklab))
	return _push_palette(PaletteCommand.new(_document, spread, "Gradient (OKLab)" if in_oklab else "Gradient (RGB)"))


## Writes `colors` into the entries from `first` on (snapped to the bit depth).
## Refused when they would run past the end of the palette.
func write_ramp(first: int, colors: PackedColorArray) -> String:
	var palette: Palette = _document.get_palette()
	var problem: String = _palette_problem()
	if problem.is_empty() and (first < 0 or first + colors.size() > palette.size()):
		problem = "The ramp needs entries %d to %d, but the palette ends at %d." % [first,
			first + colors.size() - 1, palette.size() - 1]
	if problem.is_empty():
		problem = _derived_problem(first, first + colors.size() - 1)
	if not problem.is_empty():
		return problem
	var written: PackedColorArray = palette.get_colors()
	for at: int in colors.size():
		written[first + at] = colors[at]
	return _push_palette(PaletteCommand.new(_document, _snapped(written), "Ramp"))


## Points pixels that use a repeated colour at its first entry. The palette keeps
## its entries: the repeats become unused. Allowed on a locked palette.
func merge_duplicate_colors() -> String:
	if _busy():
		return PROBLEM_BUSY
	commit_palette_edit()
	var palette: Palette = _document.get_palette()
	var table: PackedByteArray = PaletteOps.duplicates_table(palette.get_colors())
	if PaletteOps.is_identity(table):
		return "No two entries share a colour."
	var command: PaletteCommand = PaletteCommand.new(_document, palette.get_colors(), "Merge Duplicates")
	command.remap(table)
	if command.changes_anything():
		_undo_stack.push(command)
	return ""


## The entries no opaque pixel of any layer uses.
func unused_palette_entries() -> PackedInt32Array:
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		if layer.kind != Layer.Kind.REFERENCE:
			pictures.append(layer.get_image())
	var used: PackedByteArray = PaletteOps.used_indices(pictures)
	var unused: PackedInt32Array = PackedInt32Array()
	for at: int in _document.get_palette().size():
		if used[at] == 0:
			unused.append(at)
	return unused


## Gives the palette `count` entries (2 to 256). New entries are black; pixels of
## removed entries move to the closest remaining colour.
func resize_palette(count: int) -> String:
	var palette: Palette = _document.get_palette()
	var problem: String = _palette_problem()
	if problem.is_empty() and (count < Palette.MIN_SIZE or count > Palette.MAX_SIZE):
		problem = "A palette has 2 to 256 entries."
	if not problem.is_empty() or count == palette.size():
		return problem
	var colors: PackedColorArray = palette.get_colors()
	var command: PaletteCommand
	if count < colors.size():
		command = PaletteCommand.new(_document, colors.slice(0, count), "Resize Palette")
		command.remap(PaletteOps.shrink_table(colors, count))
	else:
		var grown: PackedColorArray = colors.duplicate()
		for at: int in count - colors.size():
			grown.append(Color.BLACK)
		command = PaletteCommand.new(_document, grown, "Resize Palette")
	return _push_palette(command)


## Reduce Colours (L-04): removes `count` entries, those whose loss changes the
## picture least (PaletteOps.reduction()): unused entries first, then the entries
## with the fewest pixels and the nearest twin. Their pixels take the closest kept
## colour; the kept entries close up in order, and the pixels, the primary,
## secondary and background indices and every cycle range are renumbered with them.
## Entries in a cycle range (the document's or a layer's own) stay, so cycling
## still works. The document's other palettes of the same size lose the same
## entries. One undo step. Refused on a machine's fixed palette, and when the
## machine makes entries from others (they must keep their places).
func reduce_palette(count: int) -> String:
	var problem: String = _palette_problem()
	if not problem.is_empty():
		return problem
	var palette: Palette = _document.get_palette()
	var size: int = palette.size()
	var choice: TargetProfiles.Choice = target_choice()
	if choice != null and choice.mode.fixed_palette != null:
		return "The machine's palette is fixed: it cannot lose entries."
	for at: int in size:
		if derived_source(at) >= 0:
			return "The machine makes some entries from others: they must keep their places."
	if count < 1:
		return "Remove at least one entry."
	if size - count < Palette.MIN_SIZE:
		return "A palette keeps at least %d entries: at most %d can go." % [Palette.MIN_SIZE, size - Palette.MIN_SIZE]
	var sets: Array[CycleRangeSet] = [_document.cycle_ranges]
	for layer: Layer in _document.get_layers():
		sets.append(layer.cycle_ranges)
	var kept: PackedByteArray = PackedByteArray()
	kept.resize(size)
	for ranges: CycleRangeSet in sets:
		for cycle: CycleRange in ranges.get_ranges():
			for at: int in range(cycle.start_index, mini(cycle.end_index, size - 1) + 1):
				kept[at] = 1
	var free: int = kept.count(0)
	if count > free:
		return "Only %d entries can go: the others are in cycle ranges." % free
	var pictures: Array[Image] = []
	for layer: Layer in _document.get_layers():
		if layer.kind != Layer.Kind.REFERENCE:
			pictures.append(layer.get_image())
	var into: PackedInt32Array = PaletteOps.reduction(palette.get_colors(), count, PaletteOps.usage(pictures), kept)
	var staying: PackedInt32Array = PaletteOps.kept_entries(into)
	var table: PackedByteArray = PaletteOps.reduction_table(into)
	var colors: PackedColorArray = PackedColorArray()
	for at: int in staying:
		colors.append(palette.get_colors()[at])
	var command: PaletteCommand = PaletteCommand.new(_document, colors, "Reduce Colours")
	command.remap(table)
	command.reduce_others(staying, size)
	var parts: Array[Command] = [command]
	for ranges: CycleRangeSet in sets:
		var moved: CycleRangeSet = ranges.clone()
		for cycle: CycleRange in moved.get_ranges():
			cycle.set_bounds(table[cycle.start_index], table[cycle.end_index])
		var change: RangesCommand = RangesCommand.new(ranges, moved, "Reduce Colours")
		if change.changes_anything():
			parts.append(change)
	if parts.size() > 1:
		_undo_stack.push(CommandGroup.new(parts, "Reduce Colours"))
	else:
		_undo_stack.push(command)
	return ""


## Sets the bits per channel later edits snap to; `snap_existing` snaps every
## colour now too.
func set_palette_bit_depth(bits: int, snap_existing: bool) -> String:
	var palette: Palette = _document.get_palette()
	var problem: String = _palette_problem()
	if problem.is_empty() and not Palette.BIT_DEPTHS.has(bits):
		problem = "Bit depth must be 2, 3, 4, 6 or 8."
	if not problem.is_empty():
		return problem
	var colors: PackedColorArray = palette.get_colors()
	if snap_existing:
		for at: int in colors.size():
			colors[at] = Palette.snap(colors[at], bits)
	var command: PaletteCommand = PaletteCommand.new(_document, colors, "Bit Depth %d" % bits)
	command.set_bit_depth(bits)
	return _push_palette(command)


## Exchanges the primary and secondary indices. A setting, not an undo step.
func swap_colors() -> void:
	var first: int = _document.primary_index
	_document.primary_index = _document.secondary_index
	_document.secondary_index = first


## Replaces the active palette with a built-in one, as one undo step. Allowed on a
## locked palette: it swaps the palette rather than editing it.
func use_builtin_palette(palette_id: StringName) -> String:
	if _busy():
		return PROBLEM_BUSY
	var chosen: Palette = BuiltinPalettes.make(palette_id)
	if chosen == null:
		return "There is no built-in palette \"%s\"." % palette_id
	return replace_palette(chosen, "Use %s" % chosen.name)


## Replaces the active palette with the one in a .pal, .gpl, .hex or .act file.
## The new palette is unlocked, at 8 bits per channel.
func import_palette(path: String) -> String:
	if _busy():
		return PROBLEM_BUSY
	var contents: PaletteFile.Contents = PaletteFile.read(path)
	if not contents.error.is_empty():
		return contents.error
	return replace_palette(Palette.new(contents.colors, contents.name), "Import Palette")


## Saves the active palette in the format of the path's extension.
func export_palette(path: String) -> String:
	commit_palette_edit()
	return PaletteFile.write(_document.get_palette(), path)


## Replaces the active palette with up to `count` colours picked from a picture.
func palette_from_image(picture: Image, count: int, palette_name: String) -> String:
	if _busy():
		return PROBLEM_BUSY
	if picture == null or picture.is_empty():
		return "There is no picture to take colours from."
	var colors: PackedColorArray = Quantizer.palette_for(picture, count)
	if colors.is_empty():
		return "The picture has no opaque pixels."
	while colors.size() < Palette.MIN_SIZE:
		colors.append(Color.BLACK)
	return replace_palette(Palette.new(colors, palette_name), "Palette from Image")


## Replaces the active palette with `chosen` (colours, size, bit depth, name and
## lock), as one undo step. Indices keep their numbers; pixels on entries past the
## new palette's end move to the nearest new colour.
func replace_palette(chosen: Palette, what: String) -> String:
	if _busy():
		return PROBLEM_BUSY
	commit_palette_edit()
	var old_colors: PackedColorArray = _document.get_palette().get_colors()
	var new_colors: PackedColorArray = chosen.get_colors()
	var command: PaletteCommand = PaletteCommand.new(_document, new_colors, what)
	command.set_bit_depth(chosen.bit_depth)
	command.set_identity(chosen.name, chosen.locked)
	if new_colors.size() < old_colors.size():
		var table: PackedByteArray = PaletteOps.identity_table()
		for at: int in range(new_colors.size(), old_colors.size()):
			table[at] = Oklab.nearest(old_colors[at], new_colors)
		command.remap(table)
	return _push_palette(command)


## Locking is a setting, not an undo step.
func set_palette_locked(on: bool) -> void:
	commit_palette_edit()
	_document.get_palette().locked = on


# Cycle ranges ----------------------------------------------------------------
# Edits go to the set the active layer animates with: the document's set when the
# layer uses it, else the layer's own. Each edit is one undo step.

const PROBLEM_RANGES_FULL: String = "A set holds at most 8 cycle ranges."


## The range set the editor shows and edits: the active layer's, or the
## document's when the layer uses it (or there is no layer).
func edited_ranges() -> CycleRangeSet:
	if _active_layer == null or _active_layer.use_document_ranges:
		return _document.cycle_ranges
	return _active_layer.cycle_ranges


## Whether the edited set is the document's.
func edits_document_ranges() -> bool:
	return edited_ranges() == _document.cycle_ranges


## Adds a range over the primary to the secondary index (at least two entries).
func add_range() -> String:
	var ranges: CycleRangeSet = edited_ranges()
	if ranges.is_full():
		return PROBLEM_RANGES_FULL
	var low: int = mini(_document.primary_index, _document.secondary_index)
	var high: int = maxi(_document.primary_index, _document.secondary_index)
	if high == low:
		high = mini(low + 3, _document.get_palette().size() - 1)
		low = maxi(0, mini(low, high - 1))
	var after: CycleRangeSet = ranges.clone()
	after.add(CycleRange.create(low, high))
	return _push_ranges(ranges, after, "Add Cycle Range")


func remove_range(at: int) -> String:
	var ranges: CycleRangeSet = edited_ranges()
	var after: CycleRangeSet = ranges.clone()
	if after.remove(at) == null:
		return "There is no range %d." % (at + 1)
	return _push_ranges(ranges, after, "Delete Cycle Range")


func move_range(from: int, to: int) -> String:
	var ranges: CycleRangeSet = edited_ranges()
	var after: CycleRangeSet = ranges.clone()
	if not after.move(from, to):
		return "There is no range to move there."
	return _push_ranges(ranges, after, "Move Cycle Range")


## Gives range `at` the bounds, speed, direction, mode and switch of `edited`.
func set_range(at: int, edited: CycleRange) -> String:
	var ranges: CycleRangeSet = edited_ranges()
	if at < 0 or at >= ranges.count():
		return "There is no range %d." % (at + 1)
	var after: CycleRangeSet = ranges.clone()
	var target: CycleRange = after.get_range(at)
	target.set_bounds(edited.start_index, edited.end_index)
	target.speed = edited.speed
	target.direction = edited.direction
	target.mode = edited.mode
	target.active = edited.active
	return _push_ranges(ranges, after, "Edit Cycle Range")


## Moves a range's ends at once, without an undo step yet: for dragging bracket
## ends. commit_range_edit() makes the undo step.
func preview_range_bounds(at: int, start: int, end: int) -> String:
	var ranges: CycleRangeSet = edited_ranges()
	if at < 0 or at >= ranges.count():
		return "There is no range %d." % (at + 1)
	if _range_edit_set != ranges:
		commit_range_edit()
		_range_edit_set = ranges
		_range_edit_before = ranges.clone()
	ranges.get_range(at).set_bounds(start, end)
	return ""


## Turns the live range edits since the last commit into one undo step.
func commit_range_edit() -> void:
	if _range_edit_set == null:
		return
	var command: RangesCommand = RangesCommand.new(_range_edit_set, _range_edit_set, "Edit Cycle Range",
		_range_edit_before)
	_range_edit_set = null
	_range_edit_before = null
	if command.changes_anything():
		_undo_stack.record(command)


## Switches the active layer between its own ranges and the document's. A layer
## setting, like the other layer switches: not an undo step.
func set_layer_uses_document_ranges(on: bool) -> String:
	if _active_layer == null:
		return PROBLEM_NO_LAYER
	commit_range_edit()
	_active_layer.use_document_ranges = on
	return ""


func _push_ranges(ranges: CycleRangeSet, after: CycleRangeSet, what: String) -> String:
	commit_range_edit()
	var command: RangesCommand = RangesCommand.new(ranges, after, what)
	if command.changes_anything():
		_undo_stack.push(command)
	return ""


# Palette set and blend (time of day) ------------------------------------------

## Adds a copy of the active palette (a starting point for Dusk or Night: same
## entries, so the picture still makes sense) and makes it active. One undo step.
func add_palette() -> String:
	if _busy():
		return PROBLEM_BUSY
	commit_palette_edit()
	if _document.palette_count() >= Document.MAX_PALETTES:
		return "A document holds at most %d palettes." % Document.MAX_PALETTES
	var copy: Palette = _document.get_palette().clone()
	copy.locked = false
	copy.name = unique_palette_name(copy.name)
	var palettes: Array[Palette] = _document.get_palettes()
	palettes.append(copy)
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Add Palette")
	command.set_palettes(palettes, palettes.size() - 1)
	return _push_palette_set(command)


## Removes a palette and its blend stops. The last palette stays. One undo step.
func remove_palette(at: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	commit_palette_edit()
	if _document.palette_count() <= 1:
		return "A document needs at least one palette."
	if at < 0 or at >= _document.palette_count():
		return "There is no palette %d." % at
	var palettes: Array[Palette] = _document.get_palettes()
	var gone: Palette = palettes[at]
	palettes.remove_at(at)
	var active: int = _document.active_palette
	if active > at or active >= palettes.size():
		active -= 1
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Delete Palette")
	command.set_palettes(palettes, maxi(0, active))
	command.blend().remove_palette(gone)
	return _push_palette_set(command)


## Renames a palette (locked ones too). One undo step.
func rename_palette(at: int, palette_name: String) -> String:
	if at < 0 or at >= _document.palette_count():
		return "There is no palette %d." % at
	var cleaned: String = palette_name.strip_edges()
	if cleaned.is_empty():
		return "A palette needs a name."
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Rename Palette")
	command.set_palette_name(_document.get_palette_at(at), cleaned)
	return _push_palette_set(command)


## Shows and edits another palette. A setting, not an undo step.
func set_active_palette(at: int) -> String:
	if _busy():
		return PROBLEM_BUSY
	if at < 0 or at >= _document.palette_count():
		return "There is no palette %d." % at
	commit_palette_edit()
	_document.active_palette = at
	return ""


## `base`, or `base N` with the lowest N from 2 that no palette uses.
func unique_palette_name(base: String) -> String:
	var used: Dictionary[String, bool] = {}
	for palette: Palette in _document.get_palettes():
		used[palette.name] = true
	if not used.has(base):
		return base
	var stem: String = base
	var match_number: RegEx = RegEx.create_from_string("^(.*) \\d+$")
	var found: RegExMatch = match_number.search(base)
	if found != null:
		stem = found.get_string(1)
	var number: int = 2
	while used.has("%s %d" % [stem, number]):
		number += 1
	return "%s %d" % [stem, number]


## Turns palette blending on or off. One undo step.
func set_blend_enabled(on: bool) -> String:
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Blend On" if on else "Blend Off")
	command.blend().enabled = on
	return _push_palette_set(command)


## Adds a stop for a palette at the end of the timeline. One undo step.
func add_blend_stop(palette_at: int, hold: float = PaletteBlend.DEFAULT_HOLD,
		fade: float = PaletteBlend.DEFAULT_FADE) -> String:
	if palette_at < 0 or palette_at >= _document.palette_count():
		return "There is no palette %d." % palette_at
	if _document.palette_blend.is_full():
		return "The timeline holds at most %d stops." % PaletteBlend.MAX_STOPS
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Add Blend Stop")
	command.blend().add_stop(PaletteBlend.Stop.new(_document.get_palette_at(palette_at), hold, fade))
	return _push_palette_set(command)


func remove_blend_stop(at: int) -> String:
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Delete Blend Stop")
	if not command.blend().remove_stop(at):
		return "There is no stop %d." % at
	return _push_palette_set(command)


func move_blend_stop(from: int, to: int) -> String:
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Move Blend Stop")
	if not command.blend().move_stop(from, to):
		return "There is no stop to move there."
	return _push_palette_set(command)


## Changes a stop's palette, hold and fade (seconds). One undo step.
func set_blend_stop(at: int, palette_at: int, hold: float, fade: float) -> String:
	if palette_at < 0 or palette_at >= _document.palette_count():
		return "There is no palette %d." % palette_at
	var command: PaletteSetCommand = PaletteSetCommand.new(_document, "Edit Blend Stop")
	if not command.blend().set_stop(at, PaletteBlend.Stop.new(_document.get_palette_at(palette_at), hold, fade)):
		return "There is no stop %d." % at
	return _push_palette_set(command)


func _push_palette_set(command: PaletteSetCommand) -> String:
	if command.changes_anything():
		_undo_stack.push(command)
	return ""


## Colours snapped to the active palette's bit depth.
func _snapped(colors: PackedColorArray) -> PackedColorArray:
	var bits: int = _document.get_palette().bit_depth
	var result: PackedColorArray = colors.duplicate()
	for at: int in result.size():
		result[at] = Palette.snap(result[at], bits)
	return result


func _palette_problem() -> String:
	if _busy():
		return PROBLEM_BUSY
	commit_palette_edit()
	if _document.get_palette().locked:
		return PROBLEM_LOCKED
	return ""


func _reorder_palette(order: PackedInt32Array, remap: bool, what: String) -> String:
	var problem: String = _palette_problem()
	if not problem.is_empty():
		return problem
	if order == PaletteOps.identity(order.size()):
		return ""
	var choice: TargetProfiles.Choice = target_choice()
	if choice != null:
		order = choice.mode.follow_order(order)
		if order.is_empty():
			return "Entries the machine makes from others follow their sources: move those instead."
	var command: PaletteCommand = PaletteCommand.new(_document,
		PaletteOps.reordered(_document.get_palette().get_colors(), order), what)
	if remap:
		command.remap(PaletteOps.follow_table(order))
		command.reorder_others(order)
	return _push_palette(command)


## Pushes a palette change, with the entries the target makes from others made
## from the new colours (M7-17).
func _push_palette(command: PaletteCommand) -> String:
	command.set_colors_after(with_derived(command.colors_after()))
	if command.changes_anything():
		_undo_stack.push(command)
	return ""


## "Layer N" with the lowest N from the layer count up that no layer uses.
func next_layer_name() -> String:
	var used: Dictionary[String, bool] = {}
	for layer: Layer in _document.get_layers():
		used[layer.name] = true
	var number: int = _document.layer_count() + 1
	while used.has("Layer %d" % number):
		number += 1
	return "Layer %d" % number


func _can_add() -> String:
	if _busy():
		return PROBLEM_BUSY
	if _document.is_full():
		return PROBLEM_FULL
	return ""


func _insert_above_active(layer: Layer, what: String) -> String:
	var layers: Array[Layer] = _document.get_layers()
	var at: int = layers.find(_active_layer)
	layers.insert(at + 1 if at >= 0 else layers.size(), layer)
	_push_layers(layers, what, layer)
	return ""


func _push_layers(layers: Array[Layer], what: String, active_then: Layer) -> void:
	_undo_stack.push(LayersCommand.new(_document, layers, what, active_then, _active_layer))
	set_active_layer(active_then)


## Why these layers cannot be merged, or "".
static func _merge_problem(layers: Array[Layer]) -> String:
	for layer: Layer in layers:
		if layer.kind != Layer.Kind.PIXEL:
			return "Only pixel layers can be merged; \"%s\" is not one." % layer.name
		if not layer.visible:
			return "Show \"%s\" before merging it." % layer.name
		if layer.locked:
			return "Unlock \"%s\" before merging it." % layer.name
	return ""


## A resized or rotated canvas puts the axis back in the middle and drops the
## selection, which was made for the old size.
func _on_size_changed(_size: Vector2i) -> void:
	centre_symmetry_axis()
	_selection.clear()


func _on_selection_changed() -> void:
	selection_changed.emit()


## Whether a stroke is under way. A floating selection is committed first, so
## that operations work on the layer as it will be.
func _busy() -> bool:
	if _tools.is_busy() or _converting != null:
		return true
	commit_float()
	commit_text()
	return false


## Keeps the active layer in the document: the top layer when it was removed.
func _on_layers_changed() -> void:
	if _document.index_of(_active_layer) >= 0:
		return
	var top: Layer = null
	if _document.layer_count() > 0:
		top = _document.get_layer(_document.layer_count() - 1)
	if top != _active_layer:
		_active_layer = top
		active_layer_changed.emit(top)
