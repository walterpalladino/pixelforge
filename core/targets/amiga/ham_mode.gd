class_name HamMode
extends TargetMode
## Amiga hold-and-modify, HAM6 (M7-20): LowRes with 6 bitplanes, where a pixel is
## one of 16 base colours (entries 0-15) or the colour to its left with one
## channel changed (HamRule). Documents hold up to 256 colours at 4 bits per
## channel (of the 4,096 HAM can show): pixels stay palette entries.
##
## Converting a full-colour picture chooses its palette (HamRule.
## palette_for_picture(): 16 base colours, then the colours a HAM encoding uses
## most) and then, row by row, each pixel among the entries it can reach.

const PLANES: int = 6


func _init(mode_id: StringName, mode_name: String, lace: int) -> void:
	super(mode_id, mode_name, AmigaProfile.screens_of(320, lace))
	colors = Palette.MAX_SIZE
	bit_depth = AmigaProfile.BIT_DEPTH
	start_palette = BuiltinPalettes.make(&"db32")
	rules.append(HamRule.new())
	attribute_views.append(HamCodesView.new())


## The picture's own palette, whatever the document's: HAM needs colours its
## pixels can reach from their neighbours.
func palette_for(rgb: Image, palette: Palette) -> Palette:
	var chosen: Palette = palette.clone()
	chosen.locked = false
	chosen.set_colors(HamRule.palette_for_picture(rgb, colors))
	return fitted_palette(chosen)
