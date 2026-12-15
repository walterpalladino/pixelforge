extends SceneTree
## M5-19 in a real game project: makes a new Godot project, exports the test
## document (GodotExportFixture) into its "art" folder, lets Godot import it
## (with the .import settings the export wrote), then runs the scene there on a
## real screen and compares each frame with FrameCompositor, pixel for pixel. It
## also checks that the scene plays by itself. Needs a real screen:
##   "$GODOT_BIN" --path . --script res://tools/check_godot_export.gd

const TIMES: Array[float] = [0.0, 0.05, 0.1, 0.25, 0.3333, 0.5, 0.75, 1.0, 1.2, 1.5, 2.0, 2.6, 3.3, 4.1, 5.0, 7.77]
const PROJECT: String = """config_version=5

[application]

config/name="PixelForge export check"

[rendering]

renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
"""
## Runs inside the sample project.
const CHECK: String = """extends SceneTree

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var times: PackedStringArray = FileAccess.get_file_as_string("res://expected/times.txt").split("\\n", false)
	var viewport: SubViewport = SubViewport.new()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var packed: PackedScene = load("res://art/sunset.tscn")
	var scene: Node2D = packed.instantiate()
	scene.set("playing", false)
	viewport.add_child(scene)
	root.add_child(viewport)
	var first: Image = Image.load_from_file("res://expected/frame_0.png")
	viewport.size = first.get_size()
	var wrong: int = 0
	var checked: int = 0
	for at: int in times.size():
		scene.set("time", times[at].to_float())
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shown: Image = viewport.get_texture().get_image()
		shown.convert(Image.FORMAT_RGBA8)
		var expected: Image = Image.load_from_file("res://expected/frame_%d.png" % at)
		expected.convert(Image.FORMAT_RGBA8)
		for y: int in expected.get_height():
			for x: int in expected.get_width():
				var want: Color = expected.get_pixel(x, y)
				var got: Color = shown.get_pixel(x, y)
				checked += 1
				var same: bool = got.a8 == 0 if want.a8 == 0 else got == want
				if not same:
					wrong += 1
					if wrong <= 10:
						print("frame %s at (%d, %d): got %s, want %s" % [times[at], x, y, got, want])
	print("%d frames, %d pixels, %d different" % [times.size(), checked, wrong])
	scene.set("time", 0.0)
	scene.set("playing", true)
	var before: Image = viewport.get_texture().get_image()
	for frame: int in 30:
		await process_frame
	var moved: float = scene.get("time")
	var after: Image = viewport.get_texture().get_image()
	var plays: bool = moved > 0.2 and before.get_data() != after.get_data()
	print("playing: time %.3f s, picture changed: %s" % [moved, before.get_data() != after.get_data()])
	quit(0 if wrong == 0 and plays else 1)
"""


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var sample: String = ProjectSettings.globalize_path("user://godot_export_check")
	_remove(sample)
	DirAccess.make_dir_recursive_absolute(sample.path_join("art"))
	DirAccess.make_dir_recursive_absolute(sample.path_join("expected"))
	_write(sample.path_join("project.godot"), PROJECT)
	_write(sample.path_join("check.gd"), CHECK)
	# The expected frames are data for the check, not assets to import.
	_write(sample.path_join("expected/.gdignore"), "")
	var document: Document = GodotExportFixture.document()
	var outcome: PictureExport.Outcome = GodotExport.write(document, sample.path_join("art"), "sunset",
		LayerView.SHADER.code)
	if not outcome.is_ok():
		print("export failed: ", outcome.error)
		quit(1)
		return
	var times: PackedStringArray = PackedStringArray()
	for at: int in TIMES.size():
		FrameCompositor.rgba_at(document, TIMES[at]).save_png(sample.path_join("expected/frame_%d.png" % at))
		times.append(str(TIMES[at]))
	_write(sample.path_join("expected/times.txt"), "\n".join(times))
	var godot: String = OS.get_executable_path()
	var output: Array = []
	var status: int = OS.execute(godot, ["--headless", "--path", sample, "--import"], output, true)
	if status != 0:
		print("import failed (%d)" % status)
		quit(1)
		return
	output.clear()
	status = OS.execute(godot, ["--path", sample, "--script", "res://check.gd"], output, true)
	for text: String in output:
		for line: String in text.split("\n"):
			if not line.contains("Case mismatch") and not line.contains("open_internal") and not line.is_empty() \
					and not line.begins_with("Godot Engine") and not line.begins_with("OpenGL API"):
				print(line)
	print("Godot export check %s" % ("passed" if status == 0 else "FAILED"))
	quit(status)


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(sub))
	DirAccess.remove_absolute(folder)
