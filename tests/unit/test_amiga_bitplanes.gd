extends GdUnitTestSuite
## M7-19: the Amiga's bitplane views. "Bitplanes" draws each pixel's index as a
## grey (past the mode's colours red), "Plane N" one plane's bits; the status bar
## gives the index and plane bits, and how many entries the active layer uses
## compared with the mode's.


func before_test() -> void:
	AppSettings.folder = create_temp_dir("amiga_planes")


func after_test() -> void:
	AppSettings.folder = "user://"


func _session(profile_id: StringName, mode_id: StringName) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(profile_id, mode_id, &"pal")).is_empty()
	return session


func _names(mode: TargetMode) -> Array[String]:
	var found: Array[String] = []
	for view: AttributeView in mode.attribute_views:
		found.append(view.name)
	return found


## A picture of the given indices in a row, background 0.
func _shown(indices: Array[int]) -> AttributePicture:
	var picture: Image = IndexImage.create(Vector2i(indices.size(), 1))
	for x: int in indices.size():
		IndexImage.put(picture, x, 0, indices[x], IndexImage.OPAQUE)
	return AttributePicture.new(picture, 0, Palette.grayscale(64).get_colors())


func test_every_amiga_mode_has_its_planes() -> void:
	var ocs: TargetProfile = TargetProfiles.find(AmigaProfile.ID)
	assert_array(_names(ocs.get_mode(&"lowres"))) \
		.contains_exactly(["Bitplanes", "Plane 0", "Plane 1", "Plane 2", "Plane 3", "Plane 4"])
	assert_int(ocs.get_mode(&"hires_laced").attribute_views.size()).is_equal(5)
	assert_int(ocs.get_mode(&"ehb").attribute_views.size()).is_equal(7)
	assert_array(_names(TargetProfiles.find(AmigaEcsProfile.ID).get_mode(&"superhires"))) \
		.contains_exactly(["Bitplanes", "Plane 0", "Plane 1"])
	var all: BitplaneView = ocs.get_mode(&"lowres").attribute_views[0] as BitplaneView
	assert_str(String(all.id)).is_equal("bitplanes")
	assert_object(all.cell).is_equal(Vector2i.ONE)
	assert_bool(all.reports_usage).is_true()


func test_values_and_descriptions_give_the_plane_bits() -> void:
	var shown: AttributePicture = _shown([21, 40])
	var all: BitplaneView = BitplaneView.new(5)
	var names: Array[String] = []
	for field: AttributeField in all.fields():
		names.append(field.name)
	assert_array(names).contains_exactly(["Index", "Plane 0", "Plane 1", "Plane 2", "Plane 3", "Plane 4"])
	assert_array(Array(all.values(shown, Vector2i(0, 0)))).contains_exactly([21, 1, 0, 1, 0, 1])
	assert_str(all.describe(shown, Vector2i(0, 0))).is_equal("Index 21, planes 10101")
	assert_str(all.describe(shown, Vector2i(1, 0))).is_equal("Index 40: past the 5 planes")
	assert_str(BitplaneView.new(5, 2).describe(shown, Vector2i(0, 0))).is_equal("Plane 2: 1 (index 21)")
	assert_str(BitplaneView.new(5, 1).describe(shown, Vector2i(0, 0))).is_equal("Plane 1: 0 (index 21)")
	for field: int in all.fields().size():
		assert_bool(all.can_edit(field)).is_false()


func test_views_draw_greys_planes_and_entries_past_the_limit() -> void:
	var shown: AttributePicture = _shown([0, 31, 21, 40])
	var into: Image = Image.create_empty(4, 1, false, Image.FORMAT_RGBA8)
	BitplaneView.new(5).render(shown, Rect2i(0, 0, 4, 1), into)
	assert_object(into.get_pixel(0, 0)).is_equal(Color.BLACK)
	assert_object(into.get_pixel(1, 0)).is_equal(Color.WHITE)
	assert_float(into.get_pixel(2, 0).r).is_equal_approx(21.0 / 31.0, 0.01)
	assert_object(into.get_pixel(3, 0)).is_equal(BitplaneView.PAST_LIMIT)
	BitplaneView.new(5, 0).render(shown, Rect2i(0, 0, 4, 1), into)
	assert_object(into.get_pixel(0, 0)).is_equal(Color.BLACK)
	assert_object(into.get_pixel(1, 0)).is_equal(Color.WHITE)
	assert_object(into.get_pixel(2, 0)).is_equal(Color.WHITE)
	assert_object(into.get_pixel(3, 0)).is_equal(BitplaneView.PAST_LIMIT)


func test_planes_cannot_be_painted() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"lowres")
	assert_object(session.paint_view()).is_null()


func test_the_layer_s_entries_are_told_against_the_mode_s() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"lowres")
	var layer: Layer = session.get_active_layer()
	layer.name = "Sky"
	assert_str(session.describe_entry_usage(layer)).is_equal("Sky: no pixels")
	var indices: PackedInt32Array = PackedInt32Array([0, 3, 12])
	for x: int in indices.size():
		layer.set_pixel(x, 0, indices[x])
	layer.mark_changed(Rect2i(0, 0, 3, 1))
	assert_str(session.describe_entry_usage(layer)).is_equal("Sky: 3 of 32 entries, highest 12 (4 planes)")
	# The count follows the pixels.
	layer.set_pixel(5, 5, 30)
	layer.mark_changed(Rect2i(5, 5, 1, 1))
	assert_str(session.describe_entry_usage(layer)).is_equal("Sky: 4 of 32 entries, highest 30 (5 planes)")
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	colors.append_array(Palette.grayscale(16).get_colors())
	session.document.get_palette().set_colors(colors)
	layer.set_pixel(6, 5, 40)
	layer.mark_changed(Rect2i(6, 5, 1, 1))
	assert_str(session.describe_entry_usage(layer)).is_equal("Sky: 5 entries, 1 past the first 32")


func test_the_status_bar_gives_the_bits_and_the_usage() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"hires")
	var layer: Layer = session.get_active_layer()
	layer.name = "Logo"
	layer.set_pixel(2, 2, 9)
	layer.mark_changed(Rect2i(2, 2, 1, 1))
	assert_bool(session.attributes.show_view(&"bitplanes")).is_true()
	assert_str(session.describe_attributes(Vector2i(2, 2))) \
		.is_equal("Index 9, planes 1001 · Logo: 1 of 16 entries, highest 9 (4 planes)")
	assert_bool(session.attributes.show_view(&"plane_3")).is_true()
	assert_str(session.describe_attributes(Vector2i(2, 2))) \
		.is_equal("Plane 3: 1 (index 9) · Logo: 1 of 16 entries, highest 9 (4 planes)")


func test_the_view_menu_offers_each_plane() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	assert_str(screen.session.new_target_document(AmigaProfile.ID, &"ehb", &"ntsc")).is_empty()
	screen.choose_attributes(&"plane_5")
	assert_str(screen.session.attributes.get_view().name).is_equal("Plane 5")
	screen.toggle_attributes()
	assert_object(screen.session.attributes.get_view()).is_null()
	screen.toggle_attributes()
	assert_str(screen.session.attributes.get_view().name).is_equal("Plane 5")
