extends GdUnitTestSuite
## Project rules that Godot's own warnings do not cover. See D-02 in TODO.md.

const SOURCE_ROOTS: Array[String] = ["core", "editor", "ui"]
## Only these files may use Variant: JSON values are untyped.
const VARIANT_ALLOWED: Array[String] = ["res://core/io/json_reader.gd"]
## Folders whose scripts are plain classes, testable without a scene.
const NO_NODES: Array[String] = ["core/model", "core/raster", "core/io", "core/targets"]
## What each layer may not mention.
const FORBIDDEN_LAYERS: Dictionary[String, Array] = {
	"core/model": ["core/raster", "core/io", "core/export", "core/view", "core/targets", "editor", "ui"],
	"core/raster": ["core/io", "core/export", "core/view", "core/targets", "editor", "ui"],
	"core/io": ["core/raster", "core/export", "core/view", "core/targets", "editor", "ui"],
	"core/export": ["core/view", "core/targets", "editor", "ui"],
	"core/view": ["core/io", "core/export", "core/targets", "editor", "ui"],
	"core/targets": ["core/export", "core/view", "editor", "ui"],
	"editor": ["ui"],
}


func test_no_variant_outside_the_json_reader() -> void:
	var word: RegEx = RegEx.create_from_string("\\bVariant\\b")
	for root: String in SOURCE_ROOTS:
		for path: String in _scripts_in("res://" + root):
			if not VARIANT_ALLOWED.has(path) and word.search(_code_of(path)) != null:
				fail("%s uses Variant" % path)


func test_no_inferred_or_untyped_variables() -> void:
	# Godot's warnings catch most of these; this also catches `:=` in constants.
	var inferred: RegEx = RegEx.create_from_string(":=")
	for root: String in SOURCE_ROOTS:
		for path: String in _scripts_in("res://" + root):
			if inferred.search(_code_of(path)) != null:
				fail("%s uses :=" % path)


func test_lower_layers_have_no_nodes() -> void:
	for root: String in NO_NODES:
		for path: String in _scripts_in("res://" + root):
			var script: GDScript = load(path)
			assert_bool(ClassDB.is_parent_class(script.get_instance_base_type(), "Node")) \
				.override_failure_message("%s extends a Node" % path).is_false()


func test_layers_only_use_layers_below() -> void:
	var class_paths: Dictionary[String, String] = {}
	for info: Dictionary in ProjectSettings.get_global_class_list():
		var name: String = info["class"]
		var path: String = info["path"]
		class_paths[name] = path.trim_prefix("res://")
	var word: RegEx = RegEx.create_from_string("\\b[A-Z]\\w+\\b")
	for layer: String in FORBIDDEN_LAYERS:
		for path: String in _scripts_in("res://" + layer):
			for found: RegExMatch in word.search_all(_code_of(path)):
				var used: String = class_paths.get(found.get_string(), "")
				for forbidden: String in FORBIDDEN_LAYERS[layer]:
					if used.begins_with(forbidden + "/"):
						fail("%s must not use %s" % [path, found.get_string()])


## The script without comments and string contents.
func _code_of(path: String) -> String:
	var strings: RegEx = RegEx.create_from_string("\"(\\\\.|[^\"\\\\\\n])*\"")
	var comments: RegEx = RegEx.create_from_string("#[^\\n]*")
	var text: String = FileAccess.get_file_as_string(path)
	return comments.sub(strings.sub(text, "\"\"", true), "", true)


func _scripts_in(folder: String) -> Array[String]:
	var found: Array[String] = []
	if not DirAccess.dir_exists_absolute(folder):
		return found
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == "gd":
			found.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		found.append_array(_scripts_in(folder.path_join(sub)))
	return found
