extends GdUnitTestSuite
## M7-13: the C64's screen RAM and colour RAM views. Multicolour pictures offer
## Screen & Colour RAM, then Screen RAM (the high and low nibbles) and Colour RAM
## alone. Painting a slot a colour another slot of the cell holds swaps the slots
## and leaves the pixels, so colours can be moved between screen and colour RAM.
## The Attribute tool paints through the view shown.

const BLACK: int = 0
const WHITE: int = 1
const RED: int = 2
const CYAN: int = 3
const PURPLE: int = 4
const GREEN: int = 5
const BLUE: int = 6
const YELLOW: int = 7

var _folder: String = ""


func before_test() -> void:
	AppSettings.folder = create_temp_dir("c64_ram_views")
	_folder = create_temp_dir("c64_ram_views_files")


func after_test() -> void:
	AppSettings.folder = "user://"


func _mode() -> TargetMode:
	return TargetProfiles.find(C64Profile.ID).get_mode(&"multicolor")


func _view(view_id: StringName) -> CellSlotsView:
	for view: AttributeView in _mode().attribute_views:
		if view.id == view_id:
			return view as CellSlotsView
	return null


func _names(view: AttributeView) -> Array:
	return view.fields().map(func(field: AttributeField) -> String: return field.name)


## A 4×8 cell: red the most, then cyan, then purple, on black.
func _shown(cells: TargetCells = null) -> AttributePicture:
	var picture: Image = Image.create_empty(8, 8, false, IndexImage.FORMAT)
	picture.fill(IndexImage.encode(BLACK, IndexImage.OPAQUE))
	picture.fill_rect(Rect2i(0, 0, 4, 3), IndexImage.encode(RED, IndexImage.OPAQUE))
	picture.fill_rect(Rect2i(0, 3, 4, 2), IndexImage.encode(CYAN, IndexImage.OPAQUE))
	picture.fill_rect(Rect2i(0, 5, 4, 1), IndexImage.encode(PURPLE, IndexImage.OPAQUE))
	var kept: TargetCells = cells if cells != null else TargetCells.make(Vector2i(8, 8), Vector2i(4, 8), 3)
	return AttributePicture.new(picture, BLACK, BuiltinPalettes.make(&"c64_pepto").get_colors(), kept)


func _session() -> EditorSession:
	var session: EditorSession = EditorSession.new(Document.create(Vector2i(8, 8)))
	assert_str(session.new_target_document(C64Profile.ID, &"multicolor", &"screen")).is_empty()
	var layer: Layer = session.get_active_layer()
	var image: Image = layer.get_image()
	image.fill_rect(Rect2i(0, 0, 4, 3), IndexImage.encode(RED, IndexImage.OPAQUE))
	image.fill_rect(Rect2i(0, 3, 4, 2), IndexImage.encode(CYAN, IndexImage.OPAQUE))
	image.fill_rect(Rect2i(0, 5, 4, 1), IndexImage.encode(PURPLE, IndexImage.OPAQUE))
	layer.set_image(image)
	return session


func test_multicolour_offers_each_ram_alone() -> void:
	var names: Array = _mode().attribute_views.map(func(view: AttributeView) -> String: return view.name)
	assert_array(names.slice(0, 3)).contains_exactly(["Screen & Colour RAM", "Screen RAM", "Colour RAM"])
	assert_array(_names(_view(&"screen_ram"))).contains_exactly(["Screen hi", "Screen lo"])
	assert_array(_names(_view(&"colour_ram"))).contains_exactly(["Colour RAM"])
	assert_bool(_view(&"colour_ram").can_edit(0)).is_true()
	assert_bool(_view(&"colour_ram").can_edit(1)).is_false()
	# The formats still write through the whole view.
	assert_str(KoalaFormat._view(_mode()).id).is_equal("screen_colour_ram")


func test_the_parts_show_their_slots() -> void:
	var shown: AttributePicture = _shown()
	assert_array(Array(_view(&"screen_ram").values(shown, Vector2i.ZERO))).contains_exactly([RED, CYAN])
	assert_array(Array(_view(&"colour_ram").values(shown, Vector2i(3, 7)))).contains_exactly([PURPLE])
	assert_str(_view(&"colour_ram").describe(shown, Vector2i.ZERO)).is_equal("Colour RAM 4")
	# Colour RAM: the whole cell; Screen RAM: high nibble above, low below.
	var into: Image = Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	_view(&"colour_ram").render(shown, Rect2i(0, 0, 4, 8), into)
	assert_object(into.get_pixel(0, 0)).is_equal(shown.color_of(PURPLE))
	assert_object(into.get_pixel(3, 7)).is_equal(shown.color_of(PURPLE))
	_view(&"screen_ram").render(shown, Rect2i(0, 0, 4, 8), into)
	assert_object(into.get_pixel(0, 0)).is_equal(shown.color_of(RED))
	assert_object(into.get_pixel(0, 7)).is_equal(shown.color_of(CYAN))


func test_a_colour_moves_between_slots() -> void:
	var shown: AttributePicture = _shown()
	var before: PackedByteArray = shown.data.duplicate()
	# Red into the colour RAM: red and purple swap slots, the pixels stay.
	assert_bool(_view(&"colour_ram").set_value(shown, Vector2i.ZERO, 0, RED)).is_true()
	assert_object(shown.data).is_equal(before)
	assert_array(Array(_view(&"screen_colour_ram").values(shown, Vector2i.ZERO))).contains_exactly([PURPLE, CYAN, RED])
	# Kept: the slots stay where they were put.
	assert_array(Array(shown.cells.colors_at(Vector2i.ZERO))).contains_exactly([PURPLE, CYAN, RED])
	# A colour the cell does not have recolours the slot's pixels.
	assert_bool(_view(&"colour_ram").set_value(shown, Vector2i.ZERO, 0, GREEN)).is_true()
	assert_int(shown.index_at(0, 0)).is_equal(GREEN)
	assert_int(shown.index_at(0, 3)).is_equal(CYAN)
	assert_int(shown.index_at(0, 5)).is_equal(PURPLE)
	# Both screen nibbles at once, swapped with each other.
	var again: AttributePicture = _shown()
	before = again.data.duplicate()
	assert_bool(_view(&"screen_ram").paint(again, Vector2i.ZERO, PackedInt32Array([CYAN, RED]))).is_true()
	assert_object(again.data).is_equal(before)
	assert_array(Array(_view(&"screen_colour_ram").values(again, Vector2i.ZERO))).contains_exactly([CYAN, RED, PURPLE])
	# Cyan moves up and green is new: cyan pixels stay, red ones (whose colour
	# leaves) take green.
	var third: AttributePicture = _shown()
	assert_bool(_view(&"screen_ram").paint(third, Vector2i.ZERO, PackedInt32Array([CYAN, GREEN]))).is_true()
	assert_int(third.index_at(0, 3)).is_equal(CYAN)
	assert_int(third.index_at(0, 0)).is_equal(GREEN)
	assert_int(third.index_at(0, 5)).is_equal(PURPLE)
	assert_array(Array(_view(&"screen_colour_ram").values(third, Vector2i.ZERO))).contains_exactly([CYAN, GREEN, PURPLE])


func test_a_moved_colour_is_written_where_it_was_put() -> void:
	var shown: AttributePicture = _shown(TargetCells.make(Vector2i(160, 200), Vector2i(4, 8), 3))
	var picture: Image = Image.create_empty(160, 200, false, IndexImage.FORMAT)
	picture.fill(IndexImage.encode(BLACK, IndexImage.OPAQUE))
	picture.blit_rect(shown.picture, Rect2i(0, 0, 8, 8), Vector2i.ZERO)
	var whole: AttributePicture = AttributePicture.new(picture, BLACK, shown.colors, shown.cells)
	assert_bool(_view(&"colour_ram").set_value(whole, Vector2i.ZERO, 0, RED)).is_true()
	var bytes: PackedByteArray = KoalaFormat.new().write(whole, _mode())
	assert_int(bytes[KoalaFormat.COLOUR_AT]).is_equal(RED)
	assert_int(bytes[KoalaFormat.SCREEN_AT]).is_equal(PURPLE << 4 | CYAN)
	# Red pixels (top row) now read 11, purple ones 01.
	assert_int(bytes[KoalaFormat.bitmap_address(0, 0, 0)]).is_equal(0b11_11_11_11)
	assert_int(bytes[KoalaFormat.bitmap_address(0, 0, 5)]).is_equal(0b01_01_01_01)


func test_the_attribute_tool_paints_through_the_view_shown() -> void:
	var session: EditorSession = _session()
	# No view shown: the whole one, Screen hi = primary, Screen lo = secondary.
	assert_str(session.paint_view().id).is_equal("screen_colour_ram")
	assert_bool(session.attributes.show_view(&"colour_ram")).is_true()
	assert_str(session.paint_view().id).is_equal("colour_ram")
	session.document.primary_index = RED
	assert_bool(session.tools.select(&"attribute")).is_true()
	var layer: Layer = session.get_active_layer()
	var before: PackedByteArray = layer.get_image().get_data()
	session.press(Vector2i(1, 1), Tool.Ink.PRIMARY)
	session.release(Vector2i(1, 1), Tool.Ink.PRIMARY)
	assert_object(layer.get_image().get_data()).is_equal(before)
	assert_array(Array(session.attributes_at(Vector2i.ZERO))).contains_exactly([RED])
	assert_str(session.describe_attributes(Vector2i.ZERO)).is_equal("Colour RAM 2")
	# One undo step puts the slots back.
	assert_bool(session.undo()).is_true()
	assert_array(Array(session.attributes_at(Vector2i.ZERO))).contains_exactly([PURPLE])
	# A view that cannot paint (Cell Colours paints too; hide the view): back to the first.
	assert_bool(session.attributes.show_view(&"")).is_false()
	assert_str(session.paint_view().id).is_equal("screen_colour_ram")


func test_shared_sprite_colours_are_not_swapped() -> void:
	var view: CellSlotsView = TargetProfiles.find(C64Profile.ID).get_mode(C64Profile.SPRITE_MULTICOLOR) \
		.attribute_views[0] as CellSlotsView
	var picture: Image = Image.create_empty(12, 21, false, IndexImage.FORMAT)
	picture.fill(IndexImage.encode(BLACK, IndexImage.OPAQUE))
	picture.fill_rect(Rect2i(0, 0, 12, 4), IndexImage.encode(WHITE, IndexImage.OPAQUE))
	picture.fill_rect(Rect2i(0, 4, 12, 2), IndexImage.encode(YELLOW, IndexImage.OPAQUE))
	picture.fill_rect(Rect2i(0, 6, 12, 1), IndexImage.encode(RED, IndexImage.OPAQUE))
	var shown: AttributePicture = AttributePicture.new(picture, BLACK,
		BuiltinPalettes.make(&"c64_pepto").get_colors(), TargetCells.make(Vector2i(12, 21), Vector2i(12, 21), 3))
	# The sprite colour painted a shared colour: its pixels take it.
	assert_bool(view.set_value(shown, Vector2i.ZERO, 0, WHITE)).is_true()
	assert_int(shown.index_at(0, 6)).is_equal(WHITE)
	assert_int(shown.index_at(0, 4)).is_equal(YELLOW)
