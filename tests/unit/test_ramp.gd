extends GdUnitTestSuite
## Colour ramps, writing them into the palette, and the ramp editor.


func _lab(color: Color) -> Vector3:
	return Oklab.from_color(color)


func _hue_gap(color: Color, target: float) -> float:
	return absf(wrapf(Oklab.to_lch(_lab(color)).z - target, -PI, PI))


func _ramp(base: Color, steps: int, shift: float) -> Ramp:
	var ramp: Ramp = Ramp.new()
	ramp.base = base
	ramp.steps = steps
	ramp.hue_shift = shift
	return ramp


# Ramp ---------------------------------------------------------------------------

func test_ramp_runs_dark_to_light_through_the_base() -> void:
	var ramp: Ramp = _ramp(Color8(180, 70, 60), 7, 8.0)
	var colors: PackedColorArray = ramp.colors()
	assert_int(colors.size()).is_equal(7)
	assert_int(ramp.get_base_step()).is_equal(3)
	assert_that(colors[3]).is_equal(Color8(180, 70, 60))
	for at: int in range(1, colors.size()):
		assert_float(_lab(colors[at]).x).is_greater(_lab(colors[at - 1]).x)
	assert_float(_lab(colors[0]).x).is_equal_approx(ramp.darkest, 0.01)
	assert_float(_lab(colors[6]).x).is_equal_approx(ramp.lightest, 0.01)


func test_lightness_steps_are_even_on_each_side() -> void:
	var ramp: Ramp = _ramp(Color8(60, 120, 90), 9, 0.0)
	var colors: PackedColorArray = ramp.colors()
	var below: float = _lab(colors[1]).x - _lab(colors[0]).x
	var above: float = _lab(colors[8]).x - _lab(colors[7]).x
	for at: int in range(1, 5):
		assert_float(_lab(colors[at]).x - _lab(colors[at - 1]).x).is_equal_approx(below, 0.01)
	for at: int in range(5, 9):
		assert_float(_lab(colors[at]).x - _lab(colors[at - 1]).x).is_equal_approx(above, 0.01)


func test_hue_shift_warms_highlights_and_cools_shadows() -> void:
	var base: Color = Color8(60, 150, 70)
	var flat: PackedColorArray = _ramp(base, 7, 0.0).colors()
	var shifted: PackedColorArray = _ramp(base, 7, 12.0).colors()
	# Without a shift the hue stays (where the colour has enough chroma).
	assert_float(_hue_gap(flat[4], Oklab.to_lch(_lab(base)).z)).is_less(0.05)
	for at: int in range(4, 7):
		assert_float(_hue_gap(shifted[at], Ramp.WARM_HUE)).is_less(_hue_gap(flat[at], Ramp.WARM_HUE))
	for at: int in range(0, 3):
		assert_float(_hue_gap(shifted[at], Ramp.COOL_HUE)).is_less(_hue_gap(flat[at], Ramp.COOL_HUE))


func test_hue_never_turns_past_its_target() -> void:
	assert_float(Ramp.turned(deg_to_rad(70.0), Ramp.WARM_HUE, deg_to_rad(40.0))).is_equal_approx(Ramp.WARM_HUE, 0.0001)
	assert_float(Ramp.turned(deg_to_rad(10.0), deg_to_rad(350.0), deg_to_rad(5.0))) \
		.is_equal_approx(deg_to_rad(5.0), 0.0001)


func test_greys_stay_grey_and_colours_stay_in_gamut() -> void:
	for color: Color in _ramp(Color8(128, 128, 128), 8, 20.0).colors():
		assert_float(absf(color.r - color.g) + absf(color.g - color.b)).is_less(0.02)
	var vivid: Ramp = _ramp(Color(0.0, 0.2, 1.0), 16, 15.0)
	vivid.end_saturation = 1.0
	for color: Color in vivid.colors():
		for channel: float in [color.r, color.g, color.b]:
			assert_float(channel).is_between(0.0, 1.0)


func test_base_step_and_limits() -> void:
	var ramp: Ramp = _ramp(Color.ORANGE, 5, 5.0)
	ramp.base_step = 0
	assert_that(ramp.colors()[0]).is_equal(Color.ORANGE)
	ramp.base_step = 4
	assert_that(ramp.colors()[4]).is_equal(Color.ORANGE)
	ramp.base_step = 99
	assert_int(ramp.get_base_step()).is_equal(4)
	ramp.steps = 1
	assert_int(ramp.steps).is_equal(Ramp.MIN_STEPS)
	ramp.steps = 100
	assert_int(ramp.colors().size()).is_equal(Ramp.MAX_STEPS)


# Writing ------------------------------------------------------------------------

func _session() -> EditorSession:
	return EditorSession.new(Document.create(Vector2i(8, 8), Palette.grayscale(16)))


func test_write_ramp_fills_a_run_of_entries() -> void:
	var session: EditorSession = _session()
	var colors: PackedColorArray = _ramp(Color.TEAL, 5, 6.0).colors()
	assert_str(session.write_ramp(4, colors)).is_empty()
	var palette: Palette = session.document.get_palette()
	for at: int in 5:
		assert_that(palette.get_color(4 + at)).is_equal(Palette.snap(colors[at], 8))
	assert_that(palette.get_color(3)).is_equal(Palette.grayscale(16).get_color(3))
	assert_str(session.undo_stack.undo_label()).is_equal("Ramp")
	session.undo()
	assert_bool(palette.equals(Palette.grayscale(16))).is_true()


func test_write_ramp_refusals_and_snapping() -> void:
	var session: EditorSession = _session()
	var colors: PackedColorArray = _ramp(Color.TEAL, 5, 6.0).colors()
	assert_str(session.write_ramp(12, colors)).contains("ends at 15")
	session.document.get_palette().bit_depth = 3
	session.write_ramp(0, colors)
	assert_that(session.document.get_palette().get_color(1)).is_equal(Palette.snap(colors[1], 3))
	session.set_palette_locked(true)
	assert_str(session.write_ramp(0, colors)).is_equal(EditorSession.PROBLEM_LOCKED)


func test_gradients_snap_to_the_bit_depth() -> void:
	var session: EditorSession = _session()
	session.document.get_palette().bit_depth = 3
	session.set_palette_color(0, Color.BLACK)
	session.set_palette_color(9, Color.ORANGE)
	session.spread_palette_gradient(0, 9, true)
	for at: int in 10:
		var color: Color = session.document.get_palette().get_color(at)
		assert_that(color).is_equal(Palette.snap(color, 3))


# Editor -------------------------------------------------------------------------

func _screen() -> MainScreen:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	return screen


func test_ramp_editor_previews_and_writes() -> void:
	var screen: MainScreen = _screen()
	screen.open_ramp_editor(2)
	var editor: RampEditor = screen.ramp_editor
	assert_bool(editor.visible).is_true()
	# The base starts as the first entry's colour.
	assert_that(editor.ramp.base).is_equal(screen.session.document.get_palette().get_color(2))
	editor.set_base(Color.CRIMSON)
	editor.set_steps(6)
	assert_int(editor.get_preview().size()).is_equal(6)
	assert_int(editor.get_now().size()).is_equal(6)
	assert_that(editor.get_now()[0]).is_equal(screen.session.document.get_palette().get_color(2))
	editor.write()
	assert_str(editor.status).is_equal("Ramp written.")
	var palette: Palette = screen.session.document.get_palette()
	for at: int in 6:
		assert_that(palette.get_color(2 + at)).is_equal(editor.get_preview()[at])
	assert_that(editor.get_now()[0]).is_equal(editor.get_preview()[0])


func test_ramp_editor_refuses_runs_past_the_end() -> void:
	var screen: MainScreen = _screen()
	screen.open_ramp_editor(14)
	var editor: RampEditor = screen.ramp_editor
	editor.set_steps(8)
	assert_bool((editor.find_child("Write", true, false) as Button).disabled).is_true()
	assert_int(editor.get_now().size()).is_equal(2)
	editor.write()
	assert_str(editor.status).contains("ends at 15")


func test_palette_editor_opens_the_ramp_editor_at_its_selection() -> void:
	var screen: MainScreen = _screen()
	screen.run_palette_item(MainScreen.PaletteItem.EDIT)
	screen.palette_editor.select_entry(5)
	screen.palette_editor.get_button(&"ramp").pressed.emit()
	assert_bool(screen.ramp_editor.visible).is_true()
	assert_that(screen.ramp_editor.ramp.base).is_equal(screen.session.document.get_palette().get_color(5))
