extends GdUnitTestSuite
## M7-18: Deluxe Paint ILBM for the Amiga modes. CAMG with the display mode and
## the PAL / NTSC monitor ID, the mode's bitplanes, the colour registers at 4 bits
## per channel (EHB: 32), CRNG ranges, no mask plane; an ILBM whose CAMG and size
## name a mode opens as it.

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("amiga_ilbm")
	_folder = create_temp_dir("amiga_ilbm_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _session(profile_id: StringName, mode_id: StringName, screen_id: StringName) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(profile_id, mode_id, screen_id)).is_empty()
	# The layer cycles the document's ranges, so the ILBM can hold them.
	session.get_active_layer().use_document_ranges = true
	return session


## Random pixels within the mode's colours.
func _fill(session: EditorSession, colors: int, seed_value: int) -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var size: Vector2i = session.document.size
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	for at: int in size.x * size.y:
		data[at * 2] = random.randi_range(0, colors - 1)
		data[at * 2 + 1] = IndexImage.OPAQUE
	session.get_active_layer().set_image(Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data))


func _chunk(bytes: PackedByteArray, id: String) -> IffForm.Chunk:
	return IffForm.parse(bytes).find(id)


# Display modes --------------------------------------------------------------------------

func test_display_modes_of_each_mode_and_screen() -> void:
	assert_int(AmigaProfile.camg_of(&"lowres", &"pal")).is_equal(0x21000)
	assert_int(AmigaProfile.camg_of(&"lowres", &"ntsc")).is_equal(0x11000)
	assert_int(AmigaProfile.camg_of(&"hires_laced", &"pal")).is_equal(0x29004)
	assert_int(AmigaProfile.camg_of(&"ehb", &"ntsc")).is_equal(0x11080)
	assert_int(AmigaProfile.camg_of(&"superhires_laced", &"ntsc")).is_equal(0x19024)
	assert_int(AmigaProfile.camg_of(&"nothing", &"pal")).is_equal(-1)
	assert_str(String(AmigaProfile.mode_of_camg(0x29004))).is_equal("hires_laced")
	# Older files name no monitor.
	assert_str(String(AmigaProfile.mode_of_camg(0x8004))).is_equal("hires_laced")
	assert_str(String(AmigaProfile.mode_of_camg(0x0))).is_equal("lowres")
	assert_str(String(AmigaProfile.mode_of_camg(0x84))).is_equal("ehb_laced")
	assert_str(String(AmigaProfile.mode_of_camg(0x21080))).is_equal("ehb")
	assert_str(String(AmigaProfile.mode_of_camg(0x8020))).is_equal("superhires")
	assert_str(String(AmigaProfile.mode_of_camg(0x800))).is_equal("ham")
	assert_str(String(AmigaProfile.mode_of_camg(0x21804))).is_equal("ham_laced")
	assert_int(AmigaProfile.camg_of(&"ham", &"pal")).is_equal(0x21800)
	# HiRes HAM is not an OCS mode.
	assert_str(String(AmigaProfile.mode_of_camg(0x8800))).is_empty()


# Writing --------------------------------------------------------------------------------

func test_the_file_has_the_mode_s_planes_colours_and_display_mode() -> void:
	# Mode, screen, planes, colour registers, CAMG.
	_check_file(AmigaProfile.ID, &"lowres", &"pal", 5, 32, 0x21000)
	_check_file(AmigaProfile.ID, &"hires_laced", &"ntsc", 4, 16, 0x19004)
	_check_file(AmigaProfile.ID, &"ehb", &"pal", 6, 32, 0x21080)
	_check_file(AmigaEcsProfile.ID, &"superhires", &"ntsc", 2, 4, 0x19020)


func _check_file(profile_id: StringName, mode_id: StringName, screen_id: StringName, planes: int,
		registers: int, camg: int) -> void:
	var session: EditorSession = _session(profile_id, mode_id, screen_id)
	var path: String = _path("%s_%s.iff" % [mode_id, screen_id])
	assert_str(session.export_target(path)).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var header: PackedByteArray = _chunk(bytes, "BMHD").data
	assert_int(header[8]).override_failure_message("planes of %s" % mode_id).is_equal(planes)
	assert_int(header[9]).is_equal(0)
	assert_int(header[11]).is_equal(0)
	var cmap: PackedByteArray = _chunk(bytes, "CMAP").data
	assert_int(cmap.size()).is_equal(registers * 3)
	for byte: int in cmap:
		assert_int(byte % 17).is_equal(0)
	assert_int(_chunk(bytes, "CAMG").reader().u32()).is_equal(camg)


func test_every_mode_comes_back_as_it_was() -> void:
	var seed_value: int = 1
	for profile: TargetProfile in TargetProfiles.of_platform(AmigaProfile.PLATFORM):
		for mode: TargetMode in profile.modes:
			for screen: TargetScreen in mode.screens:
				_round_trip(profile.id, mode, screen.id, seed_value)
				seed_value += 1


func _round_trip(profile_id: StringName, mode: TargetMode, screen_id: StringName, seed_value: int) -> void:
	var what: String = "%s %s" % [mode.id, screen_id]
	var session: EditorSession = _session(profile_id, mode.id, screen_id)
	_fill(session, mini(mode.colors, session.document.get_palette().size()), seed_value)
	if mode.free_colors() > 8:
		assert_str(session.set_palette_color(5, Color8(0xEE, 0x44, 0x11))).is_empty()
		session.document.cycle_ranges.add(CycleRange.create(2, 6, 12.0))
	var ham: bool = mode is HamMode
	if ham:
		# Random pixels break HAM: mended first (the colours then come back, not the entries).
		assert_str(session.fix_clashes()).is_empty()
	var path: String = _path("%s_%s.iff" % [mode.id, screen_id])
	assert_str(session.export_target(path)).override_failure_message(what).is_empty()
	assert_array(Array(session.export_warnings)).override_failure_message(what).is_empty()
	var back: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(back.import_picture(path)).override_failure_message(what).is_empty()
	var document: Document = back.document
	assert_str(TargetCheck.target_text(document)).override_failure_message(what) \
		.is_equal("%s / %s / %s" % [profile_id, mode.id, screen_id])
	assert_float(document.pixel_aspect).is_equal_approx(session.document.pixel_aspect, 0.001)
	assert_int(document.get_palette().bit_depth).is_equal(mode.bit_depth)
	if ham:
		assert_bool(_same_colours(document, session.document)).override_failure_message(what).is_true()
	else:
		assert_object(document.get_palette().get_colors()).override_failure_message(what) \
			.is_equal(session.document.get_palette().get_colors())
		assert_bool(IndexImage.same(document.get_layer(0).get_image(), session.get_active_layer().get_image())) \
			.override_failure_message(what).is_true()
	assert_int(document.cycle_ranges.count()).is_equal(session.document.cycle_ranges.count())
	assert_array(Array(TargetCheck.problems(document))).override_failure_message(what).is_empty()


## Whether two documents show the same colour at every pixel (first layer).
func _same_colours(a: Document, b: Document) -> bool:
	var first: Image = a.get_layer(0).get_image()
	var second: Image = b.get_layer(0).get_image()
	for y: int in a.size.y:
		for x: int in a.size.x:
			if a.get_palette().get_color(IndexImage.get_index(first, x, y)) \
					!= b.get_palette().get_color(IndexImage.get_index(second, x, y)):
				return false
	return true


func test_clear_pixels_are_the_background_and_no_mask_is_written() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"lowres", &"ntsc")
	session.document.background_index = 7
	var path: String = _path("clear.iff")
	assert_str(session.export_target(path)).is_empty()
	var picture: IndexedPicture = IlbmCodec.read(FileAccess.get_file_as_bytes(path)).frames[0]
	assert_bool(picture.has_transparency()).is_false()
	assert_int(IndexImage.get_index(picture.pixels, 10, 10)).is_equal(7)


func test_pictures_past_the_mode_s_colours_or_size_are_refused() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"hires", &"pal")
	var colors: PackedColorArray = session.document.get_palette().get_colors()
	colors.append_array(Palette.grayscale(16).get_colors())
	session.document.get_palette().set_colors(colors)
	session.get_active_layer().set_pixel(3, 3, 20)
	session.get_active_layer().set_pixel(4, 3, 31)
	assert_str(session.export_target(_path("past.iff"))) \
		.is_equal("2 pixels use entries past the first 16: Image > Fix Clashes mends them.")
	var format: AmigaIlbmFormat = AmigaIlbmFormat.new()
	var small: AttributePicture = AttributePicture.new(IndexImage.create(Vector2i(64, 64)), 0, colors)
	var mode: TargetMode = TargetProfiles.find(AmigaProfile.ID).get_mode(&"hires")
	assert_str(format.problems(small, mode)[0]).is_equal("The picture is 64×64; HiRes is 640×256 or 640×200.")


func test_what_deluxe_paint_cannot_show_is_told() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"lowres", &"pal")
	var smooth: CycleRange = CycleRange.create(1, 4, 6.0)
	smooth.mode = CycleRange.Mode.SMOOTH
	session.document.cycle_ranges.add(smooth)
	assert_str(session.export_target(_path("smooth.iff"))).is_empty()
	assert_array(Array(session.export_warnings)) \
		.contains(["Deluxe Paint has no Smooth cycling: those ranges cycle as Step."])
	# Formats warn about blending and colours finer than the machine's.
	var mode: TargetMode = TargetProfiles.find(AmigaProfile.ID).get_mode(&"ehb")
	var colors: PackedColorArray = mode.starting_palette().get_colors()
	colors[3] = Color8(0x12, 0x34, 0x56)
	var shown: AttributePicture = AttributePicture.new(IndexImage.create(Vector2i(320, 256)), 0, colors)
	shown.blended = true
	assert_array(Array(AmigaIlbmFormat.new().warnings(shown, mode))).contains_exactly([
		"Deluxe Paint has no palette blending: the file keeps the active palette.",
		"Colours were rounded to 4 bits per channel.",
		"Entries the machine makes from others were left to it: the file keeps only their sources."])


func test_ping_pong_ranges_are_left_out_with_a_warning() -> void:
	var session: EditorSession = _session(AmigaProfile.ID, &"lowres", &"pal")
	session.document.cycle_ranges.add(CycleRange.create(1, 4, 6.0, CycleRange.Direction.PING_PONG))
	var path: String = _path("pingpong.iff")
	assert_str(session.export_target(path)).is_empty()
	assert_str(session.export_warnings[0]).contains("Ping-pong")
	assert_object(_chunk(FileAccess.get_file_as_bytes(path), "CRNG")).is_null()


# Reading ------------------------------------------------------------------------------

func test_an_ilbm_opens_as_the_mode_its_display_mode_and_size_name() -> void:
	var colors: PackedColorArray = Palette.grayscale(16).get_colors()
	var picture: IndexedPicture = IndexedPicture.create(Vector2i(640, 200), colors)
	picture.display_mode = 0x8000
	var document: Document = PictureImport.from_contents(PictureContents.of_picture(picture), "hires").document
	assert_str(TargetCheck.target_text(document)).is_equal("amiga_ocs / hires / ntsc")
	assert_int(document.get_palette().bit_depth).is_equal(4)
	picture.display_mode = 0x8020
	assert_bool(PictureImport.from_contents(PictureContents.of_picture(picture), "x").document.has_target()).is_false()
	var shires: IndexedPicture = IndexedPicture.create(Vector2i(1280, 512), colors.slice(0, 4))
	shires.display_mode = 0x29024
	assert_str(TargetCheck.target_text(PictureImport.from_contents(PictureContents.of_picture(shires), "s").document)) \
		.is_equal("amiga_ecs / superhires_laced / pal")
	# More colours than the planes hold: no target.
	var deep: IndexedPicture = IndexedPicture.create(Vector2i(640, 200), Palette.grayscale(32).get_colors())
	IndexImage.put(deep.pixels, 0, 0, 20, IndexImage.OPAQUE)
	deep.display_mode = 0x8000
	assert_bool(PictureImport.from_contents(PictureContents.of_picture(deep), "d").document.has_target()).is_false()


func test_the_export_menu_offers_ilbm_for_every_amiga_mode() -> void:
	for profile: TargetProfile in TargetProfiles.of_platform(AmigaProfile.PLATFORM):
		for mode: TargetMode in profile.modes:
			var formats: Array[TargetExporter] = profile.exporters_for(mode.id)
			assert_int(formats.size()).is_equal(1)
			assert_str(formats[0].filter()).is_equal("*.iff ; Deluxe Paint ILBM")
