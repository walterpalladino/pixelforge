extends GdUnitTestSuite
## M5-19: Godot asset export. The files are loaded back as a game would load them
## (with the PNGs standing in for Godot's import, which tests cannot run), the
## exported cycling script runs, and the shader's sums are redone on the CPU from
## the materials it set: every frame must equal FrameCompositor's. On a real
## screen, in a real game project, tools/check_godot_export.gd does the same.

## Times to check, in seconds: steps, Smooth halves, blend holds and fades.
const TIMES: Array[float] = [0.0, 0.05, 0.1, 0.25, 0.3333, 0.5, 0.75, 1.0, 1.2, 1.5, 2.0, 2.6, 3.3, 4.1, 5.0, 7.77]

var _folder: String = ""


func before_test() -> void:
	_folder = create_temp_dir("godot_export")


func _export(doc: Document, base: String = "sunset") -> PictureExport.Outcome:
	return GodotExport.write(doc, _folder, base, LayerView.SHADER.code)


## Loads the exported scene, each PNG replaced by an ImageTexture saved beside it.
func _load_scene(base: String = "sunset") -> Node2D:
	for file: String in DirAccess.get_files_at(_folder):
		if file.get_extension() == "png":
			var texture: ImageTexture = ImageTexture.create_from_image(Image.load_from_file(_folder.path_join(file)))
			ResourceSaver.save(texture, _folder.path_join(file + ".res"))
	for file: String in DirAccess.get_files_at(_folder):
		if file.get_extension() in ["tres", "tscn"]:
			var text: String = FileAccess.get_file_as_string(_folder.path_join(file)).replace(".png\"", ".png.res\"")
			var out: FileAccess = FileAccess.open(_folder.path_join(file), FileAccess.WRITE)
			out.store_string(text)
			out.close()
	var packed: PackedScene = ResourceLoader.load(_folder.path_join(base + ".tscn"), "",
		ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	var root: Node2D = packed.instantiate() as Node2D
	add_child(root)
	return auto_free(root)


func _sprites(root: Node) -> Array[Sprite2D]:
	var found: Array[Sprite2D] = []
	for child: Node in root.get_children():
		found.append(child as Sprite2D)
	return found


## What the shader draws for the scene's visible sprites: its sums, on the CPU.
func _shade(root: Node, size: Vector2i) -> Image:
	var out: Image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for sprite: Sprite2D in _sprites(root):
		if not sprite.visible:
			continue
		var material: ShaderMaterial = sprite.material as ShaderMaterial
		var pixels: Image = sprite.texture.get_image()
		var palette_a: Texture2D = material.get_shader_parameter("palette_a")
		var palette_b: Texture2D = material.get_shader_parameter("palette_b")
		var a: Image = palette_a.get_image()
		var b: Image = palette_b.get_image()
		var weight: int = material.get_shader_parameter("palette_weight")
		var count: int = material.get_shader_parameter("range_count")
		var starts: PackedInt32Array = material.get_shader_parameter("range_start")
		var ends: PackedInt32Array = material.get_shader_parameter("range_end")
		var offsets: PackedInt32Array = material.get_shader_parameter("range_offset")
		var nexts: PackedInt32Array = material.get_shader_parameter("range_next_offset")
		var weights: PackedInt32Array = material.get_shader_parameter("range_weight")
		for y: int in size.y:
			for x: int in size.x:
				var texel: Color = pixels.get_pixel(x, y)
				if texel.g8 < 128:
					continue
				var index: int = texel.r8
				var color: Color = CycleMath.mix_colors(a.get_pixel(index, 0), b.get_pixel(index, 0), weight)
				for at: int in count:
					if index >= starts[at] and index <= ends[at]:
						var length: int = ends[at] - starts[at] + 1
						var current: int = starts[at] + (index - starts[at] + offsets[at]) % length
						var next: int = starts[at] + (index - starts[at] + nexts[at]) % length
						color = CycleMath.mix_colors(
							CycleMath.mix_colors(a.get_pixel(current, 0), b.get_pixel(current, 0), weight),
							CycleMath.mix_colors(a.get_pixel(next, 0), b.get_pixel(next, 0), weight), weights[at])
						break
				out.set_pixel(x, y, color)
	return out


func test_writes_every_file() -> void:
	var outcome: PictureExport.Outcome = _export(GodotExportFixture.document())
	assert_str(outcome.error).is_empty()
	var names: PackedStringArray = PackedStringArray()
	for path: String in outcome.files:
		names.append(path.get_file())
	assert_array(Array(names)).contains_exactly_in_any_order([
		"pixelforge_layer.gdshader", "pixelforge_cycle_clock.gd",
		"sunset_palette_1_Day.png", "sunset_palette_2_Night.png",
		"sunset_index_01_Background.png", "sunset_layer_01_Background.tres",
		"sunset_index_02_Top.png", "sunset_layer_02_Top.tres",
		"sunset_index_03_Hidden.png", "sunset_layer_03_Hidden.tres",
		"sunset.tscn"])
	for file: String in names:
		if file.ends_with(".png"):
			var settings: String = FileAccess.get_file_as_string(_folder.path_join(file + ".import"))
			assert_str(settings).contains("compress/mode=0")
			assert_str(settings).contains("mipmaps/generate=false")
	assert_str(FileAccess.get_file_as_string(_folder.path_join("pixelforge_layer.gdshader"))) \
		.is_equal(LayerView.SHADER.code)


func test_textures_hold_indices_and_palettes() -> void:
	var doc: Document = GodotExportFixture.document()
	_export(doc)
	var index: Image = Image.load_from_file(_folder.path_join("sunset_index_02_Top.png"))
	assert_that(index.get_size()).is_equal(doc.size)
	assert_int(index.get_pixel(4, 2).r8).is_equal(12)
	assert_int(index.get_pixel(4, 2).g8).is_equal(255)
	assert_int(index.get_pixel(0, 0).g8).is_equal(0)
	var night: Image = Image.load_from_file(_folder.path_join("sunset_palette_2_Night.png"))
	assert_that(night.get_size()).is_equal(Vector2i(256, 1))
	assert_that(night.get_pixel(5, 0)).is_equal(doc.get_palette_at(1).get_color(5))
	assert_that(night.get_pixel(200, 0)).is_equal(Color.BLACK)


func test_the_script_compiles_in_a_game() -> void:
	_export(GodotExportFixture.document())
	var script: GDScript = GDScript.new()
	script.source_code = FileAccess.get_file_as_string(_folder.path_join(GodotExport.SCRIPT_FILE))
	assert_int(script.reload()).is_equal(OK)
	assert_str(script.get_instance_base_type()).is_equal("Node2D")


func test_the_scene_has_a_sprite_per_layer_without_references() -> void:
	_export(GodotExportFixture.document())
	var root: Node2D = _load_scene()
	assert_str(root.name).is_equal("sunset")
	var names: Array[String] = []
	for sprite: Sprite2D in _sprites(root):
		names.append(sprite.name)
		assert_bool(sprite.centered).is_false()
	assert_array(names).is_equal(["Background", "Top", "Hidden"])
	assert_bool(_sprites(root)[2].visible).is_false()
	var ranges: Array = (_sprites(root)[1].material as ShaderMaterial).get_meta("cycle_ranges")
	assert_int(ranges.size()).is_equal(2)
	var first: Dictionary = ranges[0]
	assert_str(str(first["direction"])).is_equal("ping_pong")
	assert_str(str(first["mode"])).is_equal("smooth")


func test_the_game_draws_what_pixelforge_draws_at_every_time() -> void:
	var doc: Document = GodotExportFixture.document()
	_export(doc)
	var root: Node2D = _load_scene()
	root.set("playing", false)
	for t: float in TIMES:
		root.set("time", t)
		var expected: Image = FrameCompositor.rgba_at(doc, t)
		assert_that(_shade(root, doc.size).get_data()) \
			.override_failure_message("frame at %.4f s differs" % t).is_equal(expected.get_data())


func test_playing_moves_time_on() -> void:
	var doc: Document = GodotExportFixture.document()
	_export(doc)
	var root: Node2D = _load_scene()
	root.set("time", 0.0)
	root.set("speed_scale", 2.0)
	root.propagate_call("_process", [0.25])
	var now: float = root.get("time")
	assert_float(now).is_equal_approx(0.5, 0.000001)
	assert_that(_shade(root, doc.size).get_data()).is_equal(FrameCompositor.rgba_at(doc, 0.5).get_data())


func test_without_blend_the_materials_show_the_active_palette() -> void:
	var doc: Document = GodotExportFixture.document()
	doc.palette_blend.enabled = false
	doc.active_palette = 1
	_export(doc)
	var scene: String = FileAccess.get_file_as_string(_folder.path_join("sunset.tscn"))
	assert_str(scene).not_contains("blend_palettes")
	var root: Node2D = _load_scene()
	for t: float in [0.0, 0.4, 1.3]:
		root.set("time", t)
		assert_that(_shade(root, doc.size).get_data()).is_equal(FrameCompositor.rgba_at(doc, t).get_data())


func test_odd_names_and_pixel_aspect() -> void:
	var doc: Document = GodotExportFixture.document()
	doc.get_layer(1).name = "Top"
	doc.get_layer(0).name = "Top"
	doc.get_palette().name = "Day / \"best\""
	doc.pixel_aspect = 1.2
	var outcome: PictureExport.Outcome = _export(doc, "My Sunset")
	assert_str(outcome.error).is_empty()
	assert_bool(FileAccess.file_exists(_folder.path_join("My Sunset.tscn"))).is_true()
	var root: Node2D = _load_scene("My Sunset")
	assert_that(root.scale).is_equal(Vector2(1.2, 1.0))
	var names: Array[String] = []
	for sprite: Sprite2D in _sprites(root):
		names.append(sprite.name)
	assert_array(names).is_equal(["Top", "Top2", "Hidden"])


func test_refuses_missing_folders_and_empty_documents() -> void:
	var doc: Document = GodotExportFixture.document()
	assert_str(GodotExport.write(doc, _folder.path_join("nope"), "x", "").error).contains("does not exist")
	var empty: Document = Document.create(Vector2i(4, 4))
	empty.add_layer(empty.new_layer("Ref", Layer.Kind.REFERENCE))
	empty.remove_layer(0)
	assert_str(GodotExport.write(empty, _folder, "x", "").error).contains("no layers")


func test_session_and_file_menu() -> void:
	var session: EditorSession = EditorSession.new(GodotExportFixture.document())
	assert_str(session.export_godot(_folder.path_join("scene.tscn"))).is_empty()
	assert_bool(FileAccess.file_exists(_folder.path_join("scene_index_01_Background.png"))).is_true()
	var screen: MainScreen = auto_free(MainScreen.new())
	var menu: PopupMenu = screen.find_child("File", true, false) as PopupMenu
	var labels: Array[String] = []
	for at: int in menu.item_count:
		labels.append(menu.get_item_text(at))
	assert_array(labels).contains(["Export for Godot…"])
	screen.session.set_document(GodotExportFixture.document())
	screen.run_file_item(MainScreen.FileItem.EXPORT_GODOT)
	assert_str(screen.export_to(_folder.path_join("menu"))).is_empty()
	assert_bool(FileAccess.file_exists(_folder.path_join("menu.tscn"))).is_true()
