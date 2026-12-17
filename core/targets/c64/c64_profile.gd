class_name C64Profile
extends TargetProfile
## The Commodore 64. Its colours are the built-in "C64 (Pepto)" palette, kept
## locked; documents may keep the "C64 (Colodore)" measurement instead. Pixel
## aspects are the canvas presets' (PAL).
## - "Hires Bitmap" (M7-10): 320×200 in 8×8 cells of two of the 16 colours each
##   (the screen RAM's two nibbles: foreground where the bitmap holds a 1,
##   background where it holds a 0). Art Studio files (ArtStudioFormat).
## - "Multicolour Bitmap" (M7-11): 160×200 double-wide pixels in 4×8 cells of
##   three free colours each (screen RAM high and low nibbles, colour RAM) beside
##   one background colour for the whole picture ($D021: the document's background
##   colour). Koala Painter files (KoalaFormat). Views (M7-13): Screen & Colour
##   RAM, then each alone: Screen RAM (high and low nibbles) and Colour RAM.
## - "Hires Sprites" and "Multicolour Sprites" (M7-12): sheets of 1, 8, 32 or 64
##   sprites, 8 to a row, left to right then down. A hires sprite is 24×21 pixels
##   of one colour of its own; a multicolour sprite 12×21 double-wide pixels of one
##   colour of its own ($D027+n) and two multicolours every sprite shares ($D025,
##   $D026). Clear pixels and the document's background colour are transparent.
##   SpritePad files (SpritePadFormat) and raw 64-byte blocks (SpriteBlocksFormat).

const ID: StringName = &"c64"
const HIRES_SIZE: Vector2i = Vector2i(320, 200)
const PIXEL_ASPECT: float = 0.94
const CELL: Vector2i = Vector2i(8, 8)
const MULTICOLOR_SIZE: Vector2i = Vector2i(160, 200)
const MULTICOLOR_ASPECT: float = 1.87
const MULTICOLOR_CELL: Vector2i = Vector2i(4, 8)
const SPRITE: Vector2i = Vector2i(24, 21)
const MULTICOLOR_SPRITE: Vector2i = Vector2i(12, 21)
## Sprites in a row of a sheet.
const SPRITES_ACROSS: int = 8
## The sheets: how many sprites each holds.
const SHEETS: PackedInt32Array = [1, 8, 32, 64]
const SPRITE_HIRES: StringName = &"sprite_hires"
const SPRITE_MULTICOLOR: StringName = &"sprite_multicolor"


func _init() -> void:
	super(ID, "C64")
	var hires: TargetMode = TargetMode.new(&"hires", "Hires Bitmap",
		[TargetScreen.new(&"screen", "Screen", HIRES_SIZE, PIXEL_ASPECT)] as Array[TargetScreen])
	hires.colors = 16
	hires.bit_depth = 8
	hires.fixed_palette = BuiltinPalettes.make(&"c64_pepto")
	hires.other_palettes.append(BuiltinPalettes.make(&"c64_colodore"))
	var cells: CellColorsRule = CellColorsRule.new(CELL, 2, false, "Foreground and background")
	hires.rules.append(cells)
	hires.attribute_cell = CELL
	hires.kept_colors = 2
	hires.attribute_views.append(CellPairView.new(&"screen_ram", "Screen RAM", CELL, "Foreground", "Background"))
	hires.attribute_views.append(CellColorsView.of(cells))
	modes.append(hires)
	var multicolor: TargetMode = TargetMode.new(&"multicolor", "Multicolour Bitmap",
		[TargetScreen.new(&"screen", "Screen", MULTICOLOR_SIZE, MULTICOLOR_ASPECT)] as Array[TargetScreen])
	multicolor.colors = 16
	multicolor.bit_depth = 8
	multicolor.fixed_palette = hires.fixed_palette
	multicolor.other_palettes = hires.other_palettes
	var slots: CellColorsRule = CellColorsRule.new(MULTICOLOR_CELL, 3, true, "Three colours and the background")
	multicolor.rules.append(slots)
	multicolor.attribute_cell = MULTICOLOR_CELL
	multicolor.kept_colors = 3
	var both: CellSlotsView = CellSlotsView.new(&"screen_colour_ram", "Screen & Colour RAM", MULTICOLOR_CELL,
		PackedStringArray(["Screen hi", "Screen lo", "Colour RAM"]))
	multicolor.attribute_views.append(both)
	multicolor.attribute_views.append(both.part(&"screen_ram", "Screen RAM", PackedInt32Array([0, 1])))
	multicolor.attribute_views.append(both.part(&"colour_ram", "Colour RAM", PackedInt32Array([2])))
	multicolor.attribute_views.append(CellColorsView.of(slots))
	modes.append(multicolor)
	modes.append(_sprite_mode(SPRITE_HIRES, "Hires Sprites", SPRITE, PIXEL_ASPECT, hires))
	modes.append(_sprite_mode(SPRITE_MULTICOLOR, "Multicolour Sprites", MULTICOLOR_SPRITE, MULTICOLOR_ASPECT, hires))
	exporters.append(ArtStudioFormat.new())
	exporters.append(KoalaFormat.new())
	exporters.append(SpritePadFormat.new())
	exporters.append(SpriteBlocksFormat.new())


## The screen of a sheet of `count` sprites ("sprites_8").
static func sheet_id(count: int) -> StringName:
	return StringName("sprites_%d" % count)


## The size of a sheet of `count` sprites of `sprite` pixels.
static func sheet_size(sprite: Vector2i, count: int) -> Vector2i:
	var across: int = mini(count, SPRITES_ACROSS)
	return Vector2i(sprite.x * across, sprite.y * ceili(float(count) / across))


static func _sprite_mode(mode_id: StringName, mode_name: String, sprite: Vector2i, aspect: float,
		colours_of: TargetMode) -> TargetMode:
	var screens: Array[TargetScreen] = []
	for count: int in SHEETS:
		screens.append(TargetScreen.new(sheet_id(count), "1 sprite" if count == 1 else "%d sprites" % count,
			sheet_size(sprite, count), aspect))
	var mode: TargetMode = TargetMode.new(mode_id, mode_name, screens)
	mode.colors = 16
	mode.bit_depth = 8
	mode.fixed_palette = colours_of.fixed_palette
	mode.other_palettes = colours_of.other_palettes
	mode.attribute_cell = sprite
	if mode_id == SPRITE_HIRES:
		var rule: CellColorsRule = CellColorsRule.new(sprite, 1, true, "One colour per sprite")
		mode.rules.append(rule)
		mode.kept_colors = 1
		mode.attribute_views.append(CellSlotsView.new(&"sprite_colour", "Sprite Colour", sprite,
			PackedStringArray(["Sprite colour"])))
		mode.attribute_views.append(CellColorsView.of(rule))
	else:
		var shared: SharedColorsRule = SharedColorsRule.new(sprite, 1, 2, true,
			"One colour per sprite and two shared", "Sprite")
		mode.rules.append(shared)
		mode.kept_colors = 3
		mode.attribute_views.append(CellSlotsView.new(&"sprite_colours", "Sprite Colours", sprite,
			PackedStringArray(["Sprite colour", "Multicolour 1", "Multicolour 2"]), true, 15,
			PackedInt32Array([1, 2])))
		mode.attribute_views.append(CellColorsView.of(shared))
	return mode
