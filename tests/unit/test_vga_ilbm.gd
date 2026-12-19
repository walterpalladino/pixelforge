extends GdUnitTestSuite
## M7-27: Deluxe Paint II's planar ILBM on the PC. Mode 13h as 8 planes, 12h as
## 4, no CAMG, aspect 5:6 / 1:1, colour map at 8 bits from the 6-bit colours, 4
## CRNG chunks. Opening a planar ILBM without CAMG gives it 13h or 12h only when
## no Amiga could have made it. PBM and ILBM share .lbm: the export dialog asks.

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("vga_ilbm")
	_folder = create_temp_dir("vga_ilbm_out")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _mode(mode_id: StringName) -> TargetMode:
	return TargetProfiles.find(VgaProfile.ID).get_mode(mode_id)


## A new document of the mode, its pixels random within the mode's colours, its
## palette random at 6 bits, the layer cycling.
func _session(mode_id: StringName, seed_value: int = 11) -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(VgaProfile.ID, mode_id, VgaProfile.SCREEN)).is_empty()
	session.get_active_layer().use_document_ranges = true
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var colors: int = _mode(mode_id).colors
	var palette: Palette = session.document.get_palette()
	var chosen: PackedColorArray = PackedColorArray()
	for at: int in palette.size():
		chosen.append(Palette.snap(Color8(random.randi_range(0, 255), random.randi_range(0, 255),
			random.randi_range(0, 255)), 6))
	palette.set_colors(chosen)
	var size: Vector2i = session.document.size
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	for at: int in size.x * size.y:
		data[at * 2] = random.randi_range(0, colors - 1)
		data[at * 2 + 1] = IndexImage.OPAQUE
	session.get_active_layer().set_image(Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data))
	return session


func _export_ilbm(session: EditorSession, file_name: String) -> PackedByteArray:
	return _export_ilbm_as(session, file_name, &"vga_ilbm")


func _export_ilbm_as(session: EditorSession, file_name: String, format_id: StringName) -> PackedByteArray:
	var path: String = _path(file_name)
	assert_str(session.export_target(path, format_id)).is_empty()
	return FileAccess.get_file_as_bytes(path)


func _crngs(form: IffForm) -> Array[IffForm.Chunk]:
	var found: Array[IffForm.Chunk] = []
	for chunk: IffForm.Chunk in form.chunks:
		if chunk.id == "CRNG":
			found.append(chunk)
	return found


## A planar ILBM picture as IlbmCodec reads it, of `size` in `planes`.
func _planar(size: Vector2i, planes: int, display_mode: int = -1) -> IndexedPicture:
	var picture: IndexedPicture = IndexedPicture.create(size, Palette.grayscale(mini(1 << planes, 256)).get_colors())
	picture.bitplanes = planes
	picture.display_mode = display_mode
	return picture


func _target(picture: IndexedPicture) -> String:
	var document: Document = PictureImport.from_contents(PictureContents.of_picture(picture), "p").document
	return TargetCheck.target_text(document) if document.has_target() else ""


# Writing --------------------------------------------------------------------------------

func test_13h_and_12h_list_the_ilbm_after_the_pbm() -> void:
	var names: Array[String] = []
	for format: TargetExporter in TargetProfiles.find(VgaProfile.ID).exporters_for(VgaProfile.MODE_13H):
		names.append(format.name)
	assert_array(names).contains_exactly(["Deluxe Paint LBM", "Deluxe Paint II ILBM", "Raw screen dump",
		"PC Paintbrush PCX"])
	for mode_id: StringName in [VgaProfile.MODE_X, VgaProfile.TWEAKED_400, VgaProfile.TWEAKED_360]:
		assert_bool(TargetProfiles.find(VgaProfile.ID).exporters_for(mode_id).any(
			func(format: TargetExporter) -> bool: return format.id == &"vga_ilbm")).is_false()
	var hires: Array[TargetExporter] = TargetProfiles.find(VgaProfile.ID).exporters_for(VgaProfile.MODE_12H)
	assert_str(hires[0].name).is_equal("Deluxe Paint II ILBM")


func test_a_13h_ilbm_is_what_deluxe_paint_ii_writes() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	session.document.cycle_ranges.add(CycleRange.create(16, 31, 10.0))
	var form: IffForm = IffForm.parse(_export_ilbm(session, "mcga.lbm"))
	assert_str(form.type).is_equal("ILBM")
	var header: ByteReader = form.find("BMHD").reader()
	assert_int(header.u16()).is_equal(320)
	assert_int(header.u16()).is_equal(200)
	header.skip(4)
	assert_int(header.u8()).is_equal(8)
	assert_int(header.u8()).is_equal(0)
	assert_int(header.u8()).is_equal(1)
	header.skip(3)
	assert_int(header.u8()).is_equal(5)
	assert_int(header.u8()).is_equal(6)
	assert_int(header.u16()).is_equal(320)
	assert_int(header.u16()).is_equal(200)
	var cmap: PackedByteArray = form.find("CMAP").data
	assert_int(cmap.size()).is_equal(768)
	var palette: Palette = session.document.get_palette()
	for index: int in 256:
		var dac: PackedByteArray = VgaProfile.dac_of(palette.get_color(index))
		for channel: int in 3:
			assert_int(cmap[index * 3 + channel]).is_equal(roundi(dac[channel] * 255.0 / 63.0))
	assert_object(form.find("CAMG")).is_null()
	var crngs: Array[IffForm.Chunk] = _crngs(form)
	assert_int(crngs.size()).is_equal(4)
	# The first is the document's range; the others unused, as Deluxe Paint II pads them.
	assert_int(crngs[0].data[6]).is_equal(16)
	assert_int(crngs[0].data[7]).is_equal(31)
	assert_object(crngs[3].data).is_equal(PackedByteArray([0, 0, 0x0A, 0xAA, 0, 0, 0, 0]))


func test_a_12h_ilbm_has_4_planes_and_16_colours_at_1_to_1() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_12H)
	var form: IffForm = IffForm.parse(_export_ilbm(session, "vga.lbm"))
	assert_str(form.type).is_equal("ILBM")
	var header: PackedByteArray = form.find("BMHD").data
	assert_int(header[0] << 8 | header[1]).is_equal(640)
	assert_int(header[2] << 8 | header[3]).is_equal(480)
	assert_int(header[8]).is_equal(4)
	assert_int(header[9]).is_equal(0)
	assert_int(header[14]).is_equal(1)
	assert_int(header[15]).is_equal(1)
	assert_int(form.find("CMAP").size()).is_equal(48)
	assert_int(_crngs(form).size()).is_equal(4)
	assert_object(form.find("CAMG")).is_null()


func test_ilbm_round_trips_in_13h_and_12h() -> void:
	for mode_id: StringName in VgaIlbmFormat.MODES:
		var session: EditorSession = _session(mode_id)
		session.document.cycle_ranges.add(CycleRange.create(2, 9, 6.0))
		_export_ilbm(session, "%s.lbm" % mode_id)
		var back: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(back.import_picture(_path("%s.lbm" % mode_id))).is_empty()
		var document: Document = back.document
		assert_str(TargetCheck.target_text(document)).is_equal("vga / %s / screen" % mode_id)
		assert_float(document.pixel_aspect).is_equal_approx(session.document.pixel_aspect, 0.0001)
		assert_int(document.get_palette().bit_depth).is_equal(6)
		var colors: int = _mode(mode_id).colors
		assert_object(document.get_palette().get_colors().slice(0, colors)) \
			.is_equal(session.document.get_palette().get_colors().slice(0, colors))
		assert_bool(IndexImage.same(document.get_layer(0).get_image(), session.get_active_layer().get_image())) \
			.is_true()
		assert_int(document.cycle_ranges.count()).is_equal(1)
		assert_int(document.cycle_ranges.get_range(0).start_index).is_equal(2)
		assert_array(Array(TargetCheck.problems(document))).is_empty()


func test_more_than_4_ranges_keep_the_first_4_with_a_warning() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	for at: int in 6:
		session.document.cycle_ranges.add(CycleRange.create(at * 10, at * 10 + 5, 5.0))
	var form: IffForm = IffForm.parse(_export_ilbm(session, "many.lbm"))
	assert_array(Array(session.export_warnings)) \
		.contains_exactly(["Deluxe Paint II has 4 cycle ranges: the first 4 were kept."])
	var crngs: Array[IffForm.Chunk] = _crngs(form)
	assert_int(crngs.size()).is_equal(4)
	assert_int(crngs[3].data[6]).is_equal(30)


func test_a_file_as_deluxe_paint_ii_saves_it_opens_as_13h() -> void:
	# Deluxe Paint II's own files: no 8-bit flag in BMHD, a DPPV chunk, no CAMG.
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	var form: IffForm = IffForm.parse(_export_ilbm(session, "dp2.lbm"))
	var body: ByteWriter = ByteWriter.new(true)
	for chunk: IffForm.Chunk in form.chunks:
		if chunk.id == "BMHD":
			var header: PackedByteArray = chunk.data.duplicate()
			header[11] = 0
			IffForm.add_chunk(body, chunk.id, header)
			continue
		if chunk.id == "BODY":
			var perspective: PackedByteArray = PackedByteArray()
			perspective.resize(104)
			IffForm.add_chunk(body, "DPPV", perspective)
		IffForm.add_chunk(body, chunk.id, chunk.data)
	var path: String = _path("dp2_own.lbm")
	assert_str(PictureFile.save_bytes(IffForm.form("ILBM", body.bytes), path)).is_empty()
	var back: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(back.import_picture(path)).is_empty()
	assert_str(TargetCheck.target_text(back.document)).is_equal("vga / 13h / screen")
	assert_object(back.document.get_palette().get_colors()).is_equal(session.document.get_palette().get_colors())


func test_colours_open_as_the_dac_takes_them_value_shifted_right_2() -> void:
	# M7-28: Deluxe Paint Animation saves a level v as (v << 2) | 3 (23 for 5); the
	# VGA takes value >> 2. Rounding to the nearest level would give 6.
	for format_id: StringName in [&"vga_pbm", &"vga_ilbm"]:
		var session: EditorSession = _session(VgaProfile.MODE_13H)
		var form: IffForm = IffForm.parse(_export_ilbm_as(session, "da_%s.lbm" % format_id, format_id))
		var cmap: PackedByteArray = PackedByteArray()
		for color: Color in session.document.get_palette().get_colors():
			for value: int in VgaProfile.dac_of(color):
				cmap.append(value << 2 | 3)
		var body: ByteWriter = ByteWriter.new(true)
		for chunk: IffForm.Chunk in form.chunks:
			var data: PackedByteArray = chunk.data
			if chunk.id == "BMHD":
				data = chunk.data.duplicate()
				data[11] = 0
			IffForm.add_chunk(body, chunk.id, cmap if chunk.id == "CMAP" else data)
		var path: String = _path("da_own_%s.lbm" % format_id)
		assert_str(PictureFile.save_bytes(IffForm.form(form.type, body.bytes), path)).is_empty()
		var back: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(back.import_picture(path)).is_empty()
		assert_str(TargetCheck.target_text(back.document)).is_equal("vga / 13h / screen")
		assert_object(back.document.get_palette().get_colors()).is_equal(session.document.get_palette().get_colors())


func test_a_picture_without_a_target_keeps_its_8_bit_colours() -> void:
	var picture: IndexedPicture = IndexedPicture.create(Vector2i(320, 200), PackedColorArray([Color8(23, 23, 23),
		Color8(200, 100, 50)]))
	picture.bitplanes = 5
	var document: Document = PictureImport.from_contents(PictureContents.of_picture(picture), "p").document
	assert_bool(document.has_target()).is_false()
	assert_object(document.get_palette().get_color(0)).is_equal(Color8(23, 23, 23))


# Choosing between the two .lbm -----------------------------------------------------------

func test_lbm_writes_the_pbm_unless_the_ilbm_is_chosen() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	assert_bool(session.target_formats_share_extension()).is_true()
	assert_str(session.export_target(_path("plain.lbm"))).is_empty()
	assert_str(ByteReader.latin1(FileAccess.get_file_as_bytes(_path("plain.lbm")).slice(8, 12))).is_equal("PBM ")
	assert_str(session.target_format_for("x.lbm", &"vga_ilbm").id).is_equal("vga_ilbm")
	# An extension of another format wins over the choice; no extension takes it.
	assert_str(session.target_format_for("x.pcx", &"vga_ilbm").id).is_equal("vga_pcx")
	assert_str(session.target_format_for("x", &"vga_ilbm").id).is_equal("vga_ilbm")
	assert_str(session.target_format_for("x.raw").id).is_equal("vga_raw")
	var hires: EditorSession = _session(VgaProfile.MODE_12H)
	assert_bool(hires.target_formats_share_extension()).is_false()
	assert_str(hires.target_format_for("x.lbm").id).is_equal("vga_ilbm")


func test_the_export_dialog_asks_for_the_format_when_two_share_lbm() -> void:
	var screen: MainScreen = auto_free(MainScreen.new())
	add_child(screen)
	assert_str(screen.session.new_target_document(VgaProfile.ID, VgaProfile.MODE_13H, VgaProfile.SCREEN)).is_empty()
	screen.run_file_item(MainScreen.FileItem.EXPORT_TARGET)
	var dialog: FileDialog = _visible_dialog(screen)
	assert_int(dialog.option_count).is_equal(1)
	assert_str(dialog.get_option_name(0)).is_equal(MainScreen.FORMAT_OPTION)
	assert_array(Array(dialog.get_option_values(0))).contains_exactly(["Deluxe Paint LBM (.lbm)",
		"Deluxe Paint II ILBM (.lbm)", "Raw screen dump (.raw)", "PC Paintbrush PCX (.pcx)"])
	assert_str(screen.chosen_target_format()).is_equal("vga_pbm")
	dialog.set_option_default(0, 1)
	assert_str(screen.chosen_target_format()).is_equal("vga_ilbm")
	assert_str(screen.export_to(_path("menu"))).is_empty()
	assert_str(ByteReader.latin1(FileAccess.get_file_as_bytes(_path("menu.lbm")).slice(8, 12))).is_equal("ILBM")
	# A target whose formats all differ gets no option.
	assert_str(screen.session.new_target_document(VgaProfile.ID, VgaProfile.MODE_12H, VgaProfile.SCREEN)).is_empty()
	screen.run_file_item(MainScreen.FileItem.EXPORT_TARGET)
	dialog = _visible_dialog(screen)
	assert_int(dialog.option_count).is_equal(0)
	dialog.hide()


func _visible_dialog(screen: MainScreen) -> FileDialog:
	for found: Node in screen.find_children("*", "FileDialog", true, false):
		if (found as FileDialog).visible:
			return found as FileDialog
	return null


# Opening: which planar ILBMs are the PC's -------------------------------------------------

func test_only_planar_ilbms_no_amiga_could_make_get_a_pc_mode() -> void:
	assert_str(_target(_planar(Vector2i(320, 200), 8))).is_equal("vga / 13h / screen")
	assert_str(_target(_planar(Vector2i(320, 200), 7))).is_equal("vga / 13h / screen")
	# NTSC LowRes has 320×200 in up to 6 planes: no target without CAMG.
	assert_str(_target(_planar(Vector2i(320, 200), 5))).is_empty()
	assert_str(_target(_planar(Vector2i(320, 200), 6))).is_empty()
	# Deluxe Paint II's BLUPRINT.LBM: 640×480 in 1 plane.
	assert_str(_target(_planar(Vector2i(640, 480), 1))).is_equal("vga / 12h / screen")
	assert_str(_target(_planar(Vector2i(640, 480), 4))).is_equal("vga / 12h / screen")
	assert_str(_target(_planar(Vector2i(640, 480), 8))).is_empty()
	# With CAMG the Amiga profiles decide; the PC never takes it.
	assert_bool(_target(_planar(Vector2i(320, 200), 8, AmigaProfile.CAMG_NTSC)).begins_with("vga")).is_false()
	assert_str(_target(_planar(Vector2i(320, 200), 5, AmigaProfile.CAMG_NTSC))) \
		.is_equal("amiga_ocs / lowres / ntsc")
	# Other sizes, and pictures from other formats (no planes), stay as they are.
	assert_str(_target(_planar(Vector2i(320, 240), 8))).is_empty()
	assert_str(_target(IndexedPicture.create(Vector2i(320, 200), Palette.grayscale(256).get_colors()))).is_empty()
