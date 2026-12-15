extends GdUnitTestSuite
## Palette blending (time of day, M3-08..10): the timeline model and its maths,
## the document's palette set, session edits and undo, saving, the canvas
## uniforms and the blend dialog.

const V1_FILE: String = "res://tests/data/v1_two_palettes.pforge"


func _day() -> Palette:
	return Palette.new(PackedColorArray([Color.BLACK, Color.RED, Color.GREEN, Color.BLUE]), "Day")


func _night() -> Palette:
	return Palette.new(PackedColorArray([Color.WHITE, Color.BLUE, Color.BLUE, Color.RED]), "Night")


## Day (hold 4, fade 2) then Night (hold 2, fade 2): a 10-second loop.
func _blend(day: Palette, night: Palette) -> PaletteBlend:
	var blend: PaletteBlend = PaletteBlend.new()
	blend.add_stop(PaletteBlend.Stop.new(day, 4.0, 2.0))
	blend.add_stop(PaletteBlend.Stop.new(night, 2.0, 2.0))
	blend.enabled = true
	return blend


## A session on a Day palette with a pixel of each index in the first row.
func _session() -> EditorSession:
	var document: Document = Document.create(Vector2i(8, 8), _day())
	for x: int in 4:
		document.get_layer(0).set_pixel(x, 0, x)
	return EditorSession.new(document)


func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


# The timeline -------------------------------------------------------------------

func test_sample_holds_then_fades_and_loops() -> void:
	var day: Palette = _day()
	var night: Palette = _night()
	var blend: PaletteBlend = _blend(day, night)
	assert_float(blend.period()).is_equal(10.0)
	var held: PaletteBlend.Sample = blend.sample(1.0)
	assert_object(held.from).is_same(day)
	assert_object(held.to).is_same(day)
	assert_float(held.factor).is_equal(0.0)
	var fading: PaletteBlend.Sample = blend.sample(5.0)
	assert_object(fading.from).is_same(day)
	assert_object(fading.to).is_same(night)
	assert_float(fading.factor).is_equal_approx(0.5, 0.0001)
	assert_object(blend.sample(7.0).from).is_same(night)
	# The last stop fades back into the first.
	var back: PaletteBlend.Sample = blend.sample(9.5)
	assert_object(back.from).is_same(night)
	assert_object(back.to).is_same(day)
	assert_float(back.factor).is_equal_approx(0.75, 0.0001)
	# The loop repeats.
	assert_float(blend.sample(15.0).factor).is_equal_approx(0.5, 0.0001)
	assert_object(blend.sample(10.0).from).is_same(day)


func test_off_empty_and_single_stop_blends() -> void:
	var day: Palette = _day()
	var blend: PaletteBlend = PaletteBlend.new()
	blend.enabled = true
	assert_object(blend.sample(1.0)).is_null()
	blend.add_stop(PaletteBlend.Stop.new(day, 0.0, 0.0))
	var only: PaletteBlend.Sample = blend.sample(3.0)
	assert_object(only.from).is_same(day)
	assert_float(only.factor).is_equal(0.0)
	blend.enabled = false
	assert_object(blend.sample(3.0)).is_null()
	assert_bool(blend.is_shown()).is_false()


func test_stop_editing_limits_and_copies() -> void:
	var day: Palette = _day()
	var night: Palette = _night()
	var blend: PaletteBlend = _blend(day, night)
	# Stops come out as copies: editing one changes nothing.
	blend.get_stop(0).hold = 99.0
	assert_float(blend.get_stop(0).hold).is_equal(4.0)
	assert_bool(blend.move_stop(0, 1)).is_true()
	assert_object(blend.get_stop(0).palette).is_same(night)
	assert_bool(blend.set_stop(0, PaletteBlend.Stop.new(night, 1.0, 700.0))).is_true()
	assert_float(blend.get_stop(0).fade).is_equal(PaletteBlend.MAX_SECONDS)
	assert_bool(blend.add_stop(PaletteBlend.Stop.new(null))).is_false()
	assert_bool(blend.remove_palette(night)).is_true()
	assert_int(blend.count()).is_equal(1)
	while not blend.is_full():
		blend.add_stop(PaletteBlend.Stop.new(day))
	assert_bool(blend.add_stop(PaletteBlend.Stop.new(day))).is_false()
	var copy: PaletteBlend = blend.clone()
	assert_bool(copy.equals(blend)).is_true()
	copy.remove_stop(0)
	assert_bool(copy.equals(blend)).is_false()
	blend.assign(copy)
	assert_bool(blend.equals(copy)).is_true()


func test_the_blended_palette_mixes_in_whole_numbers() -> void:
	var document: Document = Document.create(Vector2i(8, 8), _day())
	var short: Palette = Palette.new(PackedColorArray([Color.WHITE, Color.WHITE]), "Short")
	document.add_palette(short)
	document.palette_blend.assign(_blend(document.get_palette(), short))
	# 4.5 s: a quarter into the 2-second fade from Day to Short.
	var colors: PackedColorArray = FrameCompositor.palette_at(document, 4.5)
	assert_that(colors[1]).is_equal(CycleMath.mix_colors(Color.RED, Color.WHITE, 64))
	# Past the shorter palette's end it mixes towards black, as the texture is.
	assert_that(colors[3]).is_equal(CycleMath.mix_colors(Color.BLUE, Color.BLACK, 64))
	assert_that(colors[200]).is_equal(Color.BLACK)
	# Cycling off: the active palette alone.
	assert_that(FrameCompositor.palette_at(document, 4.5, false)[1]).is_equal(Color.RED)


func test_loop_length_counts_the_blend() -> void:
	var range_loop: CycleRange = CycleRange.create(0, 3, 4.0) # 1 s = 60 frames
	var loop: CycleMath.LoopLength = CycleMath.loop_length([range_loop], 2.5)
	assert_int(loop.frames).is_equal(300)
	var document: Document = Document.create(Vector2i(8, 8), _day())
	var night: Palette = _night()
	document.add_palette(night)
	assert_float(CycleMath.blend_seconds(document)).is_equal(0.0)
	document.palette_blend.assign(_blend(document.get_palette(), night))
	assert_float(CycleMath.blend_seconds(document)).is_equal(10.0)


# The document -------------------------------------------------------------------

func test_removing_a_palette_drops_its_stops() -> void:
	var document: Document = Document.create(Vector2i(8, 8), _day())
	var night: Palette = _night()
	document.add_palette(night)
	document.palette_blend.assign(_blend(document.get_palette(), night))
	document.mark_saved("")
	document.remove_palette(1)
	assert_int(document.palette_blend.count()).is_equal(1)
	assert_bool(document.dirty).is_true()


func test_set_palettes_checks_the_list() -> void:
	var document: Document = Document.create(Vector2i(8, 8), _day())
	var day: Palette = document.get_palette()
	var night: Palette = _night()
	assert_bool(document.set_palettes([], 0)).is_false()
	assert_bool(document.set_palettes([day, day], 0)).is_false()
	assert_bool(document.set_palettes([night, day], 0)).is_true()
	assert_object(document.get_palette()).is_same(night)
	assert_int(document.index_of_palette(day)).is_equal(1)
	# Removed palettes stop reporting changes.
	document.set_palettes([night], 0)
	var seen: Array[int] = [0]
	document.palette_changed.connect(func() -> void: seen[0] += 1)
	day.set_color(0, Color.WHITE)
	assert_int(seen[0]).is_equal(0)


# Session edits and undo ---------------------------------------------------------

func test_add_palette_copies_the_active_one() -> void:
	var session: EditorSession = _session()
	assert_str(session.add_palette()).is_empty()
	var document: Document = session.document
	assert_int(document.palette_count()).is_equal(2)
	assert_int(document.active_palette).is_equal(1)
	assert_str(document.get_palette().name).is_equal("Day 2")
	assert_array(Array(document.get_palette().get_colors())).is_equal(Array(document.get_palette_at(0).get_colors()))
	session.add_palette()
	assert_str(document.get_palette().name).is_equal("Day 3")
	session.undo()
	session.undo()
	assert_int(document.palette_count()).is_equal(1)
	assert_int(document.active_palette).is_equal(0)


func test_remove_rename_and_undo_keep_the_stops() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	session.add_palette()
	assert_str(session.rename_palette(1, "  Night ")).is_empty()
	assert_str(document.get_palette().name).is_equal("Night")
	assert_str(session.rename_palette(1, " ")).is_not_empty()
	session.add_blend_stop(0)
	session.add_blend_stop(1)
	assert_str(session.remove_palette(1)).is_empty()
	assert_int(document.palette_count()).is_equal(1)
	assert_int(document.palette_blend.count()).is_equal(1)
	assert_str(session.remove_palette(0)).is_not_empty()
	session.undo()
	assert_int(document.palette_count()).is_equal(2)
	assert_int(document.palette_blend.count()).is_equal(2)
	assert_object(document.palette_blend.get_stop(1).palette).is_same(document.get_palette_at(1))
	session.undo()
	session.undo()
	session.undo()
	assert_str(document.get_palette_at(1).name).is_equal("Day 2")


func test_timeline_edits_are_undo_steps() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	session.add_palette()
	var steps: int = session.undo_stack.undo_count()
	session.add_blend_stop(0)
	session.add_blend_stop(1)
	session.set_blend_enabled(true)
	session.set_blend_stop(1, 0, 3.0, 0.5)
	session.move_blend_stop(1, 0)
	session.remove_blend_stop(1)
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 6)
	assert_int(document.palette_blend.count()).is_equal(1)
	assert_float(document.palette_blend.get_stop(0).hold).is_equal(3.0)
	# Making no change makes no step.
	session.set_blend_enabled(true)
	assert_int(session.undo_stack.undo_count()).is_equal(steps + 6)
	for at: int in 6:
		session.undo()
	assert_int(document.palette_blend.count()).is_equal(0)
	assert_bool(document.palette_blend.enabled).is_false()
	# Choosing the active palette is a setting, not an undo step.
	assert_str(session.set_active_palette(0)).is_empty()
	assert_int(session.undo_stack.undo_count()).is_equal(steps)
	assert_str(session.set_active_palette(5)).is_not_empty()


func test_moving_entries_reorders_the_other_palettes() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	session.add_palette()
	var night: Palette = document.get_palette()
	night.set_colors(_night().get_colors())
	var short: Palette = Palette.new(PackedColorArray([Color.GRAY, Color.GRAY, Color.GRAY]), "Short")
	document.add_palette(short)
	session.set_active_palette(0)
	assert_str(session.move_palette_entry(1, 3, true)).is_empty()
	# Night follows Day entry for entry; the shorter palette is left alone.
	assert_that(night.get_color(3)).is_equal(Color.BLUE)
	assert_that(night.get_color(1)).is_equal(Color.BLUE)
	assert_that(night.get_color(2)).is_equal(Color.RED)
	assert_int(document.get_layer(0).get_index(1, 0)).is_equal(3)
	session.undo()
	assert_array(Array(night.get_colors())).is_equal(Array(_night().get_colors()))
	# Without remap the pixels keep their index, so the other palettes stay.
	session.move_palette_entry(1, 3, false)
	assert_array(Array(night.get_colors())).is_equal(Array(_night().get_colors()))


# Saving -------------------------------------------------------------------------

func test_the_blend_is_saved_and_read_back() -> void:
	var session: EditorSession = _session()
	var document: Document = session.document
	session.add_palette()
	session.rename_palette(1, "Night")
	session.add_blend_stop(1, 1.5, 0.5)
	session.add_blend_stop(0, 3.0, 1.0)
	session.set_blend_enabled(true)
	var path: String = create_temp_dir("blend") + "/blend.pforge"
	assert_str(DocumentFile.write(document, path)).is_empty()
	var result: LoadResult = DocumentFile.read(path)
	assert_str(result.error).is_empty()
	var read: PaletteBlend = result.document.palette_blend
	assert_bool(read.enabled).is_true()
	assert_int(read.count()).is_equal(2)
	assert_object(read.get_stop(0).palette).is_same(result.document.get_palette_at(1))
	assert_float(read.get_stop(0).hold).is_equal(1.5)
	assert_float(read.get_stop(1).fade).is_equal(1.0)


func test_version_one_files_open_without_a_blend() -> void:
	var result: LoadResult = DocumentFile.read(ProjectSettings.globalize_path(V1_FILE))
	assert_str(result.error).is_empty()
	var document: Document = result.document
	assert_int(document.palette_count()).is_equal(2)
	assert_str(document.get_palette_at(1).name).is_equal("Night")
	assert_int(document.palette_blend.count()).is_equal(0)
	assert_bool(document.palette_blend.enabled).is_false()
	assert_int(document.get_layer(0).get_index(1, 1)).is_equal(5)
	assert_int(MigrationChain.LATEST).is_greater_equal(2)


# The canvas ---------------------------------------------------------------------

func test_the_canvas_mixes_the_two_palettes_at_the_clock_time() -> void:
	var document: Document = Document.create(Vector2i(8, 8), _day())
	var day: Palette = document.get_palette()
	var night: Palette = _night()
	document.add_palette(night)
	document.palette_blend.assign(_blend(day, night))
	var canvas: CanvasView = auto_free(CanvasView.new())
	add_child(canvas)
	canvas.set_document(document)
	canvas.set_cycle_time(5.0)
	var shader: ShaderMaterial = canvas.get_layer_views()[0].get_shader_material()
	assert_object(shader.get_shader_parameter("palette_a")).is_same(canvas.get_texture_for(day).texture)
	assert_object(shader.get_shader_parameter("palette_b")).is_same(canvas.get_texture_for(night).texture)
	var weight: int = shader.get_shader_parameter("palette_weight")
	assert_int(weight).is_equal(128)
	# The night texture follows edits to the night palette.
	night.set_color(0, Color.RED)
	assert_that(canvas.get_texture_for(night).image.get_pixel(0, 0)).is_equal(Color.RED)
	# Cycling off (Tab) shows the active palette alone.
	canvas.set_cycling_enabled(false)
	assert_object(shader.get_shader_parameter("palette_a")).is_same(canvas.palette_texture.texture)
	weight = shader.get_shader_parameter("palette_weight")
	assert_int(weight).is_equal(0)
	canvas.set_cycling_enabled(true)
	document.palette_blend.enabled = false
	assert_object(canvas.get_shown_blend()).is_null()
	weight = shader.get_shader_parameter("palette_weight")
	assert_int(weight).is_equal(0)


# The dialog ---------------------------------------------------------------------

func test_the_dialog_edits_palettes_and_stops() -> void:
	var screen: MainScreen = _screen()
	var dialog: PaletteBlendDialog = screen.blend_dialog
	var document: Document = screen.session.document
	(dialog.find_child("AddPalette", true, false) as Button).pressed.emit()
	assert_int(document.palette_count()).is_equal(2)
	assert_int(dialog.get_palette_list().item_count).is_equal(2)
	dialog.rename_active("Night")
	assert_str(document.get_palette().name).is_equal("Night")
	dialog.get_palette_list().item_selected.emit(0)
	assert_int(document.active_palette).is_equal(0)
	var add_stop: Button = dialog.find_child("AddStop", true, false) as Button
	add_stop.pressed.emit()
	screen.session.set_active_palette(1)
	add_stop.pressed.emit()
	assert_int(dialog.stop_rows()).is_equal(2)
	var hold: SpinBox = dialog.get_stop_row(1).get_node("Hold") as SpinBox
	hold.value = 1.5
	assert_float(document.palette_blend.get_stop(1).hold).is_equal(1.5)
	(dialog.find_child("Enabled", true, false) as CheckBox).toggled.emit(true)
	assert_bool(document.palette_blend.enabled).is_true()
	dialog.scrub(4.5)
	assert_float(screen.clock.time).is_equal(4.5)
	assert_str(dialog.get_now_text()).contains("to Night")
	(dialog.get_stop_row(0).get_node("Delete") as Button).pressed.emit()
	assert_int(dialog.stop_rows()).is_equal(1)
	screen.session.undo()
	assert_int(dialog.stop_rows()).is_equal(2)


func test_the_palette_menu_opens_the_dialog() -> void:
	var screen: MainScreen = _screen()
	screen.run_palette_item(MainScreen.PaletteItem.BLEND)
	assert_bool(screen.blend_dialog.visible).is_true()
	screen.blend_dialog.hide()
