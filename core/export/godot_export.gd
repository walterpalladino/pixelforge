class_name GodotExport
extends RefCounted
## The document as assets for a Godot 4 game (M5-19). Into one folder it writes:
## - "name_index_01_Layer.png": each Pixel and Text layer's index texture (red =
##   palette index, green = 255 where the layer has a pixel), hidden layers too;
## - "name_palette_1_Day.png": each palette as a 256 x 1 picture, black past its end;
## - "pixelforge_layer.gdshader": the layer shader the canvas draws with;
## - "name_layer_01_Layer.tres": a ShaderMaterial per layer, showing the frame at
##   time 0, with the layer's cycle ranges in its "cycle_ranges" metadata;
## - "pixelforge_cycle_clock.gd": the script that cycles them in the game;
## - "name.tscn": a Node2D with that script and a Sprite2D per layer, bottom first.
## Each PNG gets a ".import" file asking Godot to keep it exact (lossless, no
## mipmaps, no alpha fixing, never VRAM-compressed), since the shader reads the
## numbers in it. Files refer to each other by name, so the folder can go
## anywhere in a game project. Reference layers are left out.
##
## The shader does Smooth ranges and palette blending exactly, so nothing is lost.

const SHADER_FILE: String = "pixelforge_layer.gdshader"
const SCRIPT_FILE: String = "pixelforge_cycle_clock.gd"
## The script's text. Not a script of this project: it runs in the game.
const SCRIPT_SOURCE: String = "res://assets/godot_export/pixelforge_cycle_clock.gd.txt"
const DIRECTIONS: PackedStringArray = ["forward", "reverse", "ping_pong"]
const MODES: PackedStringArray = ["step", "smooth"]
## Godot's texture import settings for numbers, not pictures.
const IMPORT: String = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


## Writes the assets of `document` into `folder`, named after `base_name`.
## `shader_code` is the layer shader's code.
static func write(document: Document, folder: String, base_name: String, shader_code: String) -> PictureExport.Outcome:
	var outcome: PictureExport.Outcome = PictureExport.Outcome.new()
	if not DirAccess.dir_exists_absolute(folder):
		outcome.error = "The folder \"%s\" does not exist." % folder
		return outcome
	var layers: Array[Layer] = []
	for layer: Layer in document.get_layers():
		if layer.kind != Layer.Kind.REFERENCE:
			layers.append(layer)
	if layers.is_empty():
		outcome.error = "The document has no layers to export."
		return outcome
	var script: String = FileAccess.get_file_as_string(SCRIPT_SOURCE)
	if script.is_empty():
		outcome.error = "The cycling script for Godot is missing from PixelForge."
		return outcome
	var base: String = scene_file(base_name).get_basename()
	_save(shader_code.to_utf8_buffer(), folder.path_join(SHADER_FILE), outcome)
	_save(script.to_utf8_buffer(), folder.path_join(SCRIPT_FILE), outcome)
	var palette_files: PackedStringArray = PackedStringArray()
	for at: int in document.palette_count():
		var palette: Palette = document.get_palette_at(at)
		var file: String = "%s_palette_%d_%s.png" % [base, at + 1, _safe(palette.name, "Palette")]
		_save_texture(palette_image(palette), folder.path_join(file), outcome)
		palette_files.append(file)
	var texture_files: PackedStringArray = PackedStringArray()
	var material_files: PackedStringArray = PackedStringArray()
	for number: int in range(1, layers.size() + 1):
		var layer: Layer = layers[number - 1]
		var tail: String = "%02d_%s" % [number, _safe(layer.name, "Layer")]
		var texture: String = "%s_index_%s.png" % [base, tail]
		var material: String = "%s_layer_%s.tres" % [base, tail]
		_save_texture(index_image(layer), folder.path_join(texture), outcome)
		var shown: String = palette_files[document.index_of_palette(document.get_palette())]
		_save(material_text(document, layer, shown).to_utf8_buffer(), folder.path_join(material), outcome)
		texture_files.append(texture)
		material_files.append(material)
	var scene: String = scene_text(document, layers, base_name, texture_files, material_files, palette_files)
	_save(scene.to_utf8_buffer(), folder.path_join(base + ".tscn"), outcome)
	return outcome


## The scene file's name for `base_name`.
static func scene_file(base_name: String) -> String:
	var safe: String = base_name.validate_filename().strip_edges()
	return (safe if not safe.is_empty() else "Picture") + ".tscn"


## The layer's pixels as an RGB picture: red the index, green the coverage.
static func index_image(layer: Layer) -> Image:
	var picture: Image = layer.get_image().duplicate() as Image
	picture.convert(Image.FORMAT_RGB8)
	return picture


## The palette as 256 x 1 RGB, black past its end (as the canvas has it).
static func palette_image(palette: Palette) -> Image:
	var colors: PackedByteArray = PackedByteArray()
	colors.resize(FrameCompositor.WIDTH * 3)
	for index: int in palette.size():
		var color: Color = palette.get_color(index)
		colors[index * 3] = color.r8
		colors[index * 3 + 1] = color.g8
		colors[index * 3 + 2] = color.b8
	return Image.create_from_data(FrameCompositor.WIDTH, 1, false, Image.FORMAT_RGB8, colors)


## The layer's ranges as the game script reads them: the ones that animate it.
static func ranges_of(document: Document, layer: Layer) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for cycle: CycleRange in CycleMath.effective_ranges(document, layer):
		found.append({
			"start": cycle.start_index,
			"end": cycle.end_index,
			"speed": cycle.speed,
			"direction": DIRECTIONS[cycle.direction],
			"mode": MODES[cycle.mode],
		})
	return found


## A ShaderMaterial resource showing `layer` at time 0 in palette file `palette`.
static func material_text(document: Document, layer: Layer, palette: String) -> String:
	var uniforms: CycleMath.Uniforms = CycleMath.uniforms_at(CycleMath.effective_ranges(document, layer), 0.0)
	var lines: PackedStringArray = PackedStringArray([
		"[gd_resource type=\"ShaderMaterial\" load_steps=3 format=3]",
		"",
		"[ext_resource type=\"Shader\" path=\"%s\" id=\"1_shader\"]" % SHADER_FILE,
		"[ext_resource type=\"Texture2D\" path=\"%s\" id=\"2_palette\"]" % palette.c_escape(),
		"",
		"[resource]",
		"resource_local_to_scene = true",
		"shader = ExtResource(\"1_shader\")",
		"shader_parameter/palette_a = ExtResource(\"2_palette\")",
		"shader_parameter/palette_b = ExtResource(\"2_palette\")",
		"shader_parameter/palette_weight = 0",
		"shader_parameter/range_count = %d" % uniforms.count(),
		"shader_parameter/range_start = " + var_to_str(_padded(uniforms.starts)),
		"shader_parameter/range_end = " + var_to_str(_padded(uniforms.ends)),
		"shader_parameter/range_offset = " + var_to_str(_padded(uniforms.offsets)),
		"shader_parameter/range_next_offset = " + var_to_str(_padded(uniforms.next_offsets)),
		"shader_parameter/range_weight = " + var_to_str(_padded(uniforms.weights)),
		"shader_parameter/tiles = 1",
		"metadata/cycle_ranges = " + var_to_str(ranges_of(document, layer)),
		"",
	])
	return "\n".join(lines)


## The scene: the cycling script on a Node2D, and a Sprite2D per layer.
static func scene_text(document: Document, layers: Array[Layer], base_name: String, textures: PackedStringArray,
		materials: PackedStringArray, palettes: PackedStringArray) -> String:
	var resources: PackedStringArray = PackedStringArray()
	resources.append("[ext_resource type=\"Script\" path=\"%s\" id=\"script\"]" % SCRIPT_FILE)
	for at: int in layers.size():
		resources.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"index_%d\"]" % [textures[at].c_escape(), at + 1])
		resources.append("[ext_resource type=\"Material\" path=\"%s\" id=\"layer_%d\"]" % [materials[at].c_escape(), at + 1])
	var blend: PaletteBlend = document.palette_blend
	var stops: PackedStringArray = PackedStringArray()
	var holds: PackedFloat64Array = PackedFloat64Array()
	var fades: PackedFloat64Array = PackedFloat64Array()
	if blend.is_shown():
		for at: int in palettes.size():
			resources.append("[ext_resource type=\"Texture2D\" path=\"%s\" id=\"palette_%d\"]" % [palettes[at].c_escape(), at + 1])
		for stop: PaletteBlend.Stop in blend.get_stops():
			stops.append("ExtResource(\"palette_%d\")" % (document.index_of_palette(stop.palette) + 1))
			holds.append(stop.hold)
			fades.append(stop.fade)
	var lines: PackedStringArray = PackedStringArray([
		"[gd_scene load_steps=%d format=3]" % (resources.size() + 1),
		"",
	])
	lines.append_array(resources)
	lines.append("")
	lines.append("[node name=\"%s\" type=\"Node2D\"]" % _node_name(base_name, "Picture").c_escape())
	if document.pixel_aspect != 1.0:
		lines.append("scale = Vector2(%s, 1)" % var_to_str(document.pixel_aspect))
	lines.append("script = ExtResource(\"script\")")
	if blend.is_shown():
		lines.append("blend_palettes = Array[Texture2D]([%s])" % ", ".join(stops))
		lines.append("blend_holds = " + var_to_str(holds))
		lines.append("blend_fades = " + var_to_str(fades))
	var taken: PackedStringArray = PackedStringArray()
	for at: int in layers.size():
		var node: String = _node_name(layers[at].name, "Layer")
		var unique: String = node
		var copy: int = 2
		while taken.has(unique):
			unique = "%s%d" % [node, copy]
			copy += 1
		taken.append(unique)
		lines.append("")
		lines.append("[node name=\"%s\" type=\"Sprite2D\" parent=\".\"]" % unique.c_escape())
		if not layers[at].visible:
			lines.append("visible = false")
		lines.append("material = ExtResource(\"layer_%d\")" % (at + 1))
		lines.append("texture = ExtResource(\"index_%d\")" % (at + 1))
		lines.append("centered = false")
	lines.append("")
	return "\n".join(lines)


static func _padded(values: PackedInt32Array) -> PackedInt32Array:
	var padded: PackedInt32Array = values.duplicate()
	padded.resize(CycleRangeSet.MAX_RANGES)
	return padded


static func _safe(text: String, fallback: String) -> String:
	var safe: String = text.validate_filename().replace(" ", "_")
	return safe if not safe.is_empty() else fallback


static func _node_name(text: String, fallback: String) -> String:
	var node: String = text.validate_node_name().strip_edges()
	return node if not node.is_empty() else fallback


static func _save_texture(picture: Image, path: String, outcome: PictureExport.Outcome) -> void:
	_save(picture.save_png_to_buffer(), path, outcome)
	_save(IMPORT.to_utf8_buffer(), path + ".import", outcome)


static func _save(bytes: PackedByteArray, path: String, outcome: PictureExport.Outcome) -> void:
	if not outcome.is_ok():
		return
	var problem: String = PictureFile.save_bytes(bytes, path)
	if problem.is_empty():
		if not path.ends_with(".import"):
			outcome.files.append(path)
	else:
		outcome.error = problem
