extends GdUnitTestSuite
## M7-25: PC VGA files. Deluxe Paint IIe's PBM for the 256-colour modes (opening
## one of their sizes sets the mode), raw screen dumps with a 768-byte .pal of DAC
## values for every mode, and PCX (8-bit, or 4 planes for mode 12h) whose colours
## give the 6-bit values back as value >> 2.

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("vga_files")
	_folder = create_temp_dir("vga_files_out")


func after_test() -> void:
	AppSettings.folder = "user://"


func _path(file_name: String) -> String:
	return ProjectSettings.globalize_path(_folder.path_join(file_name))


func _mode(mode_id: StringName) -> TargetMode:
	return TargetProfiles.find(VgaProfile.ID).get_mode(mode_id)


## A new document of the mode, its pixels random within the mode's colours, its
## palette random at 6 bits (so every DAC value shows), the layer cycling.
func _session(mode_id: StringName, seed_value: int = 7) -> EditorSession:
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
	chosen[colors - 1] = Color.WHITE
	palette.set_colors(chosen)
	var size: Vector2i = session.document.size
	var data: PackedByteArray = PackedByteArray()
	data.resize(size.x * size.y * 2)
	for at: int in size.x * size.y:
		data[at * 2] = random.randi_range(0, colors - 1)
		data[at * 2 + 1] = IndexImage.OPAQUE
	session.get_active_layer().set_image(Image.create_from_data(size.x, size.y, false, IndexImage.FORMAT, data))
	return session


func _indices(session: EditorSession) -> PackedByteArray:
	var size: Vector2i = session.document.size
	var data: PackedByteArray = session.get_active_layer().get_image().get_data()
	var indices: PackedByteArray = PackedByteArray()
	indices.resize(size.x * size.y)
	for at: int in indices.size():
		indices[at] = data[at * 2]
	return indices


func _extensions(mode_id: StringName) -> Array[String]:
	var found: Array[String] = []
	for format: TargetExporter in TargetProfiles.find(VgaProfile.ID).exporters_for(mode_id):
		found.append(format.extension)
	return found


# The formats ----------------------------------------------------------------------------

func test_each_mode_has_its_formats() -> void:
	# 13h has Deluxe Paint IIe's PBM and Deluxe Paint II's ILBM (M7-27).
	assert_array(_extensions(VgaProfile.MODE_13H)).contains_exactly(["lbm", "lbm", "raw", "pcx"])
	for mode_id: StringName in [VgaProfile.MODE_X, VgaProfile.TWEAKED_400, VgaProfile.TWEAKED_360]:
		assert_array(_extensions(mode_id)).contains_exactly(["lbm", "raw", "pcx"])
	assert_array(_extensions(VgaProfile.MODE_12H)).contains_exactly(["lbm", "raw", "pcx"])


func test_dac_values_survive_8_bits_and_a_shift() -> void:
	# Every 6-bit level, stored at 8 bits, is the same level again as value >> 2
	# (how VGA programs load a PCX or LBM palette), and as v × 4 widened back.
	for level: int in 64:
		var color: Color = Palette.snap(Color(level / 63.0, 0.0, 0.0), 6)
		assert_int(color.r8 >> 2).is_equal(level)
		assert_int(VgaProfile.dac_of(color)[0]).is_equal(level)
		assert_int(roundi(level * 255.0 / 63.0)).is_equal(color.r8)


func test_a_picture_of_the_wrong_size_or_past_16_entries_is_refused() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_12H)
	session.get_active_layer().set_pixel(3, 3, 20)
	session.document.get_palette().set_colors(Palette.grayscale(32).get_colors())
	assert_str(session.export_target(_path("past.raw"))) \
		.is_equal("1 pixels use entries past the first 16: Image > Fix Clashes mends them.")
	assert_bool(FileAccess.file_exists(_path("past.raw"))).is_false()


# Deluxe Paint PBM -----------------------------------------------------------------------

func test_a_13h_pbm_is_what_deluxe_paint_iie_writes() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	session.document.cycle_ranges.add(CycleRange.create(16, 31, 10.0))
	var path: String = _path("scene.lbm")
	assert_str(session.export_target(path)).is_empty()
	assert_array(Array(session.export_warnings)).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	assert_str(ByteReader.latin1(bytes.slice(8, 12))).is_equal("PBM ")
	var header: ByteReader = IffForm.parse(bytes).find("BMHD").reader()
	assert_int(header.u16()).is_equal(320)
	assert_int(header.u16()).is_equal(200)
	header.skip(4)
	assert_int(header.u8()).is_equal(8)
	assert_int(header.u8()).is_equal(0)
	assert_int(header.u8()).is_equal(1)
	header.skip(3)
	# 320×200 on a 4:3 display: 5 wide to 6 tall.
	assert_int(header.u8()).is_equal(5)
	assert_int(header.u8()).is_equal(6)
	var cmap: PackedByteArray = IffForm.parse(bytes).find("CMAP").data
	assert_int(cmap.size()).is_equal(768)
	var palette: Palette = session.document.get_palette()
	for index: int in 256:
		var dac: PackedByteArray = VgaProfile.dac_of(palette.get_color(index))
		for channel: int in 3:
			assert_int(cmap[index * 3 + channel] >> 2).is_equal(dac[channel])
	assert_object(IffForm.parse(bytes).find("CRNG")).is_not_null()
	assert_object(IffForm.parse(bytes).find("CAMG")).is_null()


func test_pbm_round_trips_in_every_256_colour_mode() -> void:
	for mode_id: StringName in VgaProfile.MODES_256:
		var session: EditorSession = _session(mode_id)
		session.document.cycle_ranges.add(CycleRange.create(2, 9, 6.0))
		var path: String = _path("%s.lbm" % mode_id)
		assert_str(session.export_target(path)).is_empty()
		var back: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
		assert_str(back.import_picture(path)).is_empty()
		var document: Document = back.document
		assert_str(TargetCheck.target_text(document)).is_equal("vga / %s / screen" % mode_id)
		assert_float(document.pixel_aspect).is_equal_approx(session.document.pixel_aspect, 0.0001)
		assert_int(document.get_palette().bit_depth).is_equal(6)
		assert_object(document.get_palette().get_colors()).is_equal(session.document.get_palette().get_colors())
		assert_bool(IndexImage.same(document.get_layer(0).get_image(), session.get_active_layer().get_image())) \
			.is_true()
		assert_int(document.cycle_ranges.count()).is_equal(1)
		assert_array(Array(TargetCheck.problems(document))).is_empty()


func test_a_deluxe_paint_colour_map_of_6_bit_values_times_4_opens_exactly() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	var path: String = _path("dpaint.lbm")
	assert_str(session.export_target(path)).is_empty()
	var form: IffForm = IffForm.parse(FileAccess.get_file_as_bytes(path))
	# As Deluxe Paint IIe stores it: each DAC value shifted left 2 (white 252).
	var cmap: PackedByteArray = PackedByteArray()
	for color: Color in session.document.get_palette().get_colors():
		for value: int in VgaProfile.dac_of(color):
			cmap.append(value << 2)
	var body: ByteWriter = ByteWriter.new(true)
	for chunk: IffForm.Chunk in form.chunks:
		if chunk.id == "BMHD":
			var header: PackedByteArray = chunk.data.duplicate()
			header[11] = 0
			IffForm.add_chunk(body, chunk.id, header)
		else:
			IffForm.add_chunk(body, chunk.id, cmap if chunk.id == "CMAP" else chunk.data)
	var contents: PictureContents = IlbmCodec.read(IffForm.form("PBM ", body.bytes))
	assert_object(contents.frames[0].colors).is_equal(session.document.get_palette().get_colors())
	assert_bool(contents.frames[0].chunky).is_true()


func test_only_pbms_of_a_256_colour_mode_s_size_get_a_target() -> void:
	var picture: IndexedPicture = IndexedPicture.create(Vector2i(640, 480), Palette.grayscale(16).get_colors())
	picture.chunky = true
	assert_bool(PictureImport.from_contents(PictureContents.of_picture(picture), "big").document.has_target()) \
		.is_false()
	var ilbm: IndexedPicture = IndexedPicture.create(Vector2i(320, 200), Palette.grayscale(16).get_colors())
	assert_bool(PictureImport.from_contents(PictureContents.of_picture(ilbm), "ilbm").document.has_target()) \
		.is_false()
	var tweaked: IndexedPicture = IndexedPicture.create(Vector2i(360, 480), Palette.grayscale(256).get_colors())
	tweaked.chunky = true
	var document: Document = PictureImport.from_contents(PictureContents.of_picture(tweaked), "t").document
	assert_str(TargetCheck.target_text(document)).is_equal("vga / tweaked_360 / screen")


# Raw dumps ------------------------------------------------------------------------------

func test_a_13h_dump_is_64000_bytes_of_pixels_with_a_dac_palette() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	var path: String = _path("screen.raw")
	assert_str(session.export_target(path)).is_empty()
	var memory: PackedByteArray = FileAccess.get_file_as_bytes(path)
	assert_int(memory.size()).is_equal(64000)
	assert_object(memory).is_equal(_indices(session))
	var dac: PackedByteArray = FileAccess.get_file_as_bytes(_path("screen.pal"))
	assert_int(dac.size()).is_equal(768)
	var palette: Palette = session.document.get_palette()
	for index: int in 256:
		assert_object(dac.slice(index * 3, index * 3 + 3)).is_equal(VgaProfile.dac_of(palette.get_color(index)))
	assert_int(dac[255 * 3]).is_equal(63)


func test_unchained_dumps_are_plane_by_plane() -> void:
	var sizes: Dictionary[StringName, int] = {VgaProfile.MODE_X: 76800, VgaProfile.TWEAKED_400: 128000,
		VgaProfile.TWEAKED_360: 172800}
	for mode_id: StringName in sizes:
		var session: EditorSession = _session(mode_id)
		var path: String = _path("%s.raw" % mode_id)
		assert_str(session.export_target(path)).is_empty()
		var memory: PackedByteArray = FileAccess.get_file_as_bytes(path)
		assert_int(memory.size()).is_equal(sizes[mode_id])
		var size: Vector2i = session.document.size
		var layer: Layer = session.get_active_layer()
		@warning_ignore("integer_division")
		var plane_size: int = size.x / 4 * size.y
		# Plane 0: x 0, 4, 8...; plane 1 starts with x 1.
		assert_int(memory[0]).is_equal(layer.get_index(0, 0))
		assert_int(memory[1]).is_equal(layer.get_index(4, 0))
		assert_int(memory[plane_size]).is_equal(layer.get_index(1, 0))
		@warning_ignore("integer_division")
		assert_int(memory[3 * plane_size + size.x / 4]).is_equal(layer.get_index(3, 1))
		assert_object(VgaRawFormat.undump(memory, size, mode_id)).is_equal(_indices(session))


func test_a_12h_dump_is_4_bitplanes_and_its_colours_sit_where_the_bios_points() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_12H)
	var path: String = _path("hires.raw")
	assert_str(session.export_target(path)).is_empty()
	var memory: PackedByteArray = FileAccess.get_file_as_bytes(path)
	assert_int(memory.size()).is_equal(153600)
	var layer: Layer = session.get_active_layer()
	# Bit 7 of the first byte of plane p is bit p of pixel (0, 0).
	for plane: int in 4:
		assert_int(memory[plane * 38400] >> 7).is_equal(layer.get_index(0, 0) >> plane & 1)
	assert_object(VgaRawFormat.undump(memory, Vector2i(640, 480), VgaProfile.MODE_12H)).is_equal(_indices(session))
	var dac: PackedByteArray = FileAccess.get_file_as_bytes(_path("hires.pal"))
	assert_int(dac.size()).is_equal(768)
	var palette: Palette = session.document.get_palette()
	# Entry 6 is DAC register 20, entry 15 register 63; 8-19 stay black.
	assert_object(dac.slice(20 * 3, 21 * 3)).is_equal(VgaProfile.dac_of(palette.get_color(6)))
	assert_object(dac.slice(63 * 3, 64 * 3)).is_equal(VgaProfile.dac_of(palette.get_color(15)))
	assert_object(dac.slice(6 * 3, 7 * 3)).is_equal(PackedByteArray([0, 0, 0]))


func test_a_dump_warns_that_it_keeps_no_cycling() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_13H)
	session.document.cycle_ranges.add(CycleRange.create(2, 9, 6.0))
	assert_str(session.export_target(_path("cycling.raw"))).is_empty()
	assert_array(Array(session.export_warnings)) \
		.contains_exactly(["Raw screen dump keeps no colour cycling: the file has the active palette."])


# PCX ------------------------------------------------------------------------------------

func test_a_256_colour_pcx_round_trips_with_dac_values_times_4() -> void:
	var session: EditorSession = _session(VgaProfile.TWEAKED_400)
	var path: String = _path("tall.pcx")
	assert_str(session.export_target(path)).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	assert_int(bytes[3]).is_equal(8)
	assert_int(bytes[65]).is_equal(1)
	var at: int = bytes.size() - 768
	assert_int(bytes[at - 1]).is_equal(0x0C)
	var palette: Palette = session.document.get_palette()
	for index: int in 256:
		var dac: PackedByteArray = VgaProfile.dac_of(palette.get_color(index))
		for channel: int in 3:
			assert_int(bytes[at + index * 3 + channel] >> 2).is_equal(dac[channel])
	var picture: IndexedPicture = PcxCodec.read(bytes).frames[0]
	assert_object(picture.size).is_equal(Vector2i(320, 400))
	assert_object(picture.colors).is_equal(palette.get_colors())
	assert_object(picture.indices()).is_equal(_indices(session))


func test_a_12h_pcx_is_16_colours_in_4_planes() -> void:
	var session: EditorSession = _session(VgaProfile.MODE_12H)
	var path: String = _path("hires.pcx")
	assert_str(session.export_target(path)).is_empty()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	# 1 bit in 4 planes, 80 bytes a plane's row, the colours in the header.
	assert_int(bytes[3]).is_equal(1)
	assert_int(bytes[65]).is_equal(4)
	assert_int(bytes[66] | bytes[67] << 8).is_equal(80)
	var palette: Palette = session.document.get_palette()
	for index: int in 16:
		assert_int(bytes[16 + index * 3] >> 2).is_equal(VgaProfile.dac_of(palette.get_color(index))[0])
	var picture: IndexedPicture = PcxCodec.read(bytes).frames[0]
	assert_object(picture.size).is_equal(Vector2i(640, 480))
	assert_object(picture.colors).is_equal(palette.get_colors())
	assert_object(picture.indices()).is_equal(_indices(session))
