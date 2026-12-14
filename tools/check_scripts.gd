extends SceneTree
## Compiles every project script, so typing errors fail the build even in
## scripts no test happens to load. Run through tools/run_tests.sh.

const ROOTS: Array[String] = ["core", "editor", "ui", "tests", "tools"]


func _initialize() -> void:
	var failed: int = 0
	var checked: int = 0
	for root: String in ROOTS:
		for path: String in _scripts_in("res://" + root):
			checked += 1
			var script: GDScript = load(path) as GDScript
			if script == null or not script.can_instantiate():
				failed += 1
				printerr("FAILED: ", path)
	print("Checked %d scripts, %d failed." % [checked, failed])
	quit(1 if failed > 0 else 0)


func _scripts_in(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			found.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		found.append_array(_scripts_in(folder.path_join(sub)))
	return found
