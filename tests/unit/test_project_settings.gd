extends GdUnitTestSuite
## The project settings the GDD's technical baseline requires (M0-01 to M0-04).


func test_uses_the_compatibility_renderer() -> void:
	var method: String = ProjectSettings.get_setting("rendering/renderer/rendering_method")
	assert_str(method).is_equal("gl_compatibility")


func test_canvas_textures_use_nearest_filtering() -> void:
	var filter: int = ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")
	assert_int(filter).is_equal(Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST)


func test_typing_warnings_are_errors() -> void:
	for warning: String in ["untyped_declaration", "inferred_declaration", "unsafe_property_access",
			"unsafe_method_access", "unsafe_cast", "unsafe_call_argument"]:
		var level: int = ProjectSettings.get_setting("debug/gdscript/warnings/" + warning)
		assert_int(level).override_failure_message("%s is not an error" % warning).is_equal(2)


func test_window_is_resizable_and_hidpi_aware() -> void:
	var resizable: bool = ProjectSettings.get_setting("display/window/size/resizable")
	var hidpi: bool = ProjectSettings.get_setting("display/window/dpi/allow_hidpi")
	var width: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var height: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	assert_bool(resizable).is_true()
	assert_bool(hidpi).is_true()
	assert_int(width).is_equal(1280)
	assert_int(height).is_equal(720)


func test_no_3d_physics_engine_is_configured() -> void:
	var engine: String = ProjectSettings.get_setting("physics/3d/physics_engine", "")
	assert_str(engine).is_not_equal("Jolt Physics")


func test_ui_scale_stays_within_limits() -> void:
	assert_float(MainScreen.ui_scale_for(0.5)).is_equal(1.0)
	assert_float(MainScreen.ui_scale_for(1.5)).is_equal(1.5)
	assert_float(MainScreen.ui_scale_for(3.0)).is_equal(2.0)
