# PixelForge manual

PixelForge draws pictures with a palette: every pixel holds a palette index, not a colour. Change an entry and every pixel using it changes. Rotate a run of entries over time and the picture moves: that is *colour cycling*, the trick behind waterfalls, fire and flickering lights in old games.

- [Your first picture](#your-first-picture)
- [The screen](#the-screen)
- [Tools](#tools)
- [Colours and palettes](#colours-and-palettes)
- [Colour cycling](#colour-cycling)
- [Palette blending](#palette-blending)
- [Layers](#layers)
- [Selections and brushes](#selections-and-brushes)
- [Text](#text)
- [Canvas and view](#canvas-and-view)
- [Retro targets](#retro-targets)
- [Files, import and export](#files-import-and-export)
- [Preferences](#preferences)
- [Saving and safety](#saving-and-safety)
- [Shortcuts](#shortcuts)
- [Troubleshooting](#troubleshooting)

On a Mac, read Cmd wherever this manual says Ctrl. Every key can be changed in Edit > Preferences > Shortcuts; the keys here are the ones PixelForge comes with.

## Your first picture

1. File > **New...**: pick a size (try VGA mode 13h, 320 x 200) and a palette (try PICO-8), then **Create**.
2. Click a colour in the palette strip at the bottom with the left button (primary) and another with the right button (secondary).
3. Draw with the **Pencil** (B): the left button paints the primary colour, the right button the secondary.
4. Use the **Box** (R) and **Ellipse** (O) for shapes and the **Fill** (G) for areas.
5. File > **Save As...** keeps it as a `.pforge` document. File > **Export Picture...** makes a PNG, GIF, ILBM, BMP or PCX.

To see colour cycling at once: in the cycle ranges panel on the right, click **Add range**, then drag the ends of the bracket over the palette strip across a few colours you have used. Press **Tab** to turn cycling off and on.

## The screen

| Part | What it has |
| --- | --- |
| Menu bar | File, Edit, Image, Layer, Palette, Select, View and Help |
| Left dock | The tools, Undo, Redo and Tile Mode, and the active tool's options |
| Canvas | The picture. Wheel to zoom, middle button or Space + drag to pan |
| Right dock | Layers, the cycle ranges of the active layer, and the 1x preview |
| Palette strip | Every palette entry; the primary and secondary colours at its left |
| Playback bar | Cycling on/off, rewind, step, play/pause, the time slider and loop length |
| Status bar | The pixel under the pointer, its palette index and colour, selection size, zoom |

Hover over a button for its name and key.

The Help menu has this manual (F1), the list of keyboard shortcuts as they are now, the licences of PixelForge and of what it is made with, and the version (About PixelForge).

## Tools

| Tool | Key | How |
| --- | --- | --- |
| Pencil | B | Drag to paint with the brush. Options: size, shape, style (solid, dither, spray), pixel-perfect lines. |
| Line | L | Drag from one end to the other. Shift snaps to straight and 1:1, 1:2, 1:3 slopes. |
| Box | R | Drag a corner to corner. Outline, filled, or filled with an outline in the secondary colour. Shift: square. Alt: from the centre. |
| Ellipse | O | As the Box. Shift: circle. Alt: from the centre. |
| Fill | G | Click to fill. Solid, dither pattern, or range gradient; contiguous or the whole layer. |
| Eraser | E | Drag to make pixels transparent. Can erase only the primary index. |
| Select by Colour | W | Click to select pixels of a colour. Shift adds, Alt subtracts, Shift + Alt keeps the overlap. Tolerance takes neighbouring indices too. |
| Move | M | Drag the selection: its pixels float until you press Enter or pick another tool. |
| Text | T | Click and type. See [Text](#text). |
| Eyedropper | I | Left click picks the primary colour, right click the secondary. Holding Alt with any other tool picks too. |
| Attribute | A | With a retro target: click or drag over cells to paint their ink (primary colour), paper (secondary) and BRIGHT and FLASH. The right button swaps ink and paper. Alt-click picks a cell's ink and paper. See [Retro targets](#retro-targets). |

**Range gradient fill.** Set the Fill's style to Range gradient. The primary colour is the first index of the run and the secondary the last. Drag on the canvas from where the gradient starts to where it ends (linear), or from the centre outwards (radial); every index between the two ends is used, dithered.

**Symmetry.** The Pencil, Line, Box, Ellipse, Eraser and Fill can draw mirrored: choose the symmetry in their options. Drag the handles outside the picture's edge to move the axes.

**Locks.** A locked layer cannot be painted. Alpha lock paints only where there are already pixels. With a selection, tools paint only inside it.

## Colours and palettes

A palette has 2 to 256 entries. The **primary** colour (left button) and the **secondary** colour (right button) are indices into it. **X** swaps them.

Palette > **Edit Palette...** changes entries in RGB, HSV or hex, and can:

- move entries, either keeping the picture's colours (the pixels follow) or keeping its indices;
- spread a gradient between two entries;
- find unused entries, merge duplicates, sort by hue or brightness;
- change the palette's size and bit depth (2, 3, 4, 6 or 8 bits per channel, as old machines had);
- **reduce** the palette: type how many entries to remove in **Reduce by** and press **Reduce**.

**Reduce** keeps the entries that matter most. Changing the size always drops the last entries. Reduce instead removes the ones whose loss changes the picture least, chosen one at a time:

- unused entries and exact repeats go first;
- then colours that are both close to another entry and used by few pixels;
- a rare but distinct colour stays (a few red pixels in a grey picture).

Each removed entry's pixels take the closest kept colour, and the palette closes up. The primary, secondary and background colours follow their pixels. So do cycle ranges (the document's and each layer's own) and blended palettes of the same size. Entries inside a cycle range are never removed. Reference layers do not count as use. Reduce is refused:

- on a locked palette;
- on a machine's fixed palette (Spectrum, C64);
- where the machine makes some entries itself (Amiga Extra Half-Brite);
- when it would leave fewer than 2 entries, or would need entries inside cycle ranges.

One undo step.

Palette > **Ramp Editor...** makes a run of shades from one colour, with a hue shift per step (warmer highlights, cooler shadows).

Palette > **Use Built-in Palette** offers Game Boy, CGA, ZX Spectrum, C64 (Pepto and Colodore), EGA, PICO-8, DB16, DB32, Amstrad CPC, NES and VGA. Palette > **Import Palette...** and **Export Palette...** read and write `.pal` (JASC), `.gpl` (GIMP), `.hex` (Lospec) and `.act` (Adobe). **Palette from Image...** makes a palette from a picture's colours.

A palette can be locked in the palette editor so nothing changes it by accident.

The colour picker's **eyedropper** (the pipette beside the colour) picks a colour from anywhere on the screen. On macOS that needs the **Screen Recording** permission. Without it, PixelForge says so once, the first time the palette editor opens in a session. **Open System Settings** goes to the permission; **Don't show this again** turns the warning off for good (it is saved with the preferences; Preferences > Interface > Warnings turns it back on). Everything else works without the permission.

## Colour cycling

A **range** is a run of palette entries, from a first to a last index. While cycling, the colours of the run rotate: a pixel keeps its index, but the colour shown for that index moves along the run.

In the cycle ranges panel (right dock), for the active layer:

- **Add range** (up to 8). Each range has a first and last index, a speed in steps per second, a direction (Forward, Reverse, Ping-pong) and a mode: **Step** jumps from colour to colour, **Smooth** fades between them.
- A range can be switched off without deleting it.
- Drag the ends of a range's bracket above the palette strip to change it.
- A "!" means two ranges share entries: the first one wins there.

Each layer has its own ranges, or uses the document's ranges ("Use document ranges"). The cycling switch on a layer row turns cycling off for that layer only.

**Tab** turns cycling off and on for the whole document, so you can see the picture as stored. The playback bar plays, pauses, steps and scrubs; it shows the time and the length of one full loop.

Drawing always uses the stored index: paint with the colour as it looks with cycling off.

## Palette blending

A document can hold several palettes, such as Day, Dusk and Night. Palette > **Palette Blend...** puts them on a timeline: each stop holds its palette for some seconds, then fades into the next, and the last fades back to the first. Cycling and blending play together. The palette list there also chooses which palette you edit and draw with.

## Layers

Up to 32 layers, each with its own pixels and cycle ranges. The buttons above the list add, duplicate, delete, move up and down, merge down and flatten; the Layer menu has the same, plus Rename, Import Picture as Layer and Add Reference Image.

On a layer row: the eye shows or hides it (Alt-click shows only that layer), the lock stops painting, alpha lock paints only over existing pixels, and the cycling switch turns its cycling off.

A **Reference layer** holds a picture to trace over. It can be faded, it cannot be painted, and it is never exported.

## Selections and brushes

Select by Colour (W) or Select > **Select All** (Ctrl+A) make a selection; Select > **Deselect** (Ctrl+D) and **Invert Selection** (Ctrl+Shift+I) change it. Marching ants show it.

With a selection:

- tools paint only inside it;
- Edit > Cut, Copy, Paste (Ctrl+X, C, V), Delete, Fill Selection with Primary, Replace Secondary with Primary;
- Select > flip and rotate;
- the Move tool (M) lifts its pixels; Enter drops them, Esc puts them back;
- Image > Crop to Selection.

Copy also puts the picture on the system clipboard, for other programs.

**Custom brush.** Edit > Brush > **Make Brush from Selection** (Ctrl+B) turns the selected pixels into a brush; transparent pixels stay holes. The Pencil, Line, Box and Ellipse then draw with it. Edit > Brush can flip, rotate, double and halve it; **Use Built-in Brush** goes back to the square brush.

## Text

Pick the Text tool (T), click on the canvas and type. Shift + Enter starts a new line, Enter finishes, Esc cancels. The options choose the font (the pixel font, Godot's font, a system font, or a font file), size, spacing and an outline in the secondary colour.

Text is either drawn into the layer when you finish, or kept as a **Text layer** that can be edited later: click inside its text with the Text tool. Layer > Convert Text to Pixel Layer turns it into pixels.

Fonts loaded from files are kept inside the document, so it opens the same on any computer. Sharing the document shares the font, so its licence must allow that.

## Canvas and view

- Zoom: mouse wheel or pinch, 1x to 32x, around the pointer.
- Pan: middle button drag, Space + drag, or two-finger scroll.
- View > **Aspect Correction** shows pixels in the shape the original machine had (wide C64 multicolour pixels, tall VGA mode 13h ones).
- View > **Pixel Grid** and **Cell Grid**; their colours and the cell size are in Preferences.
- View > **Tile Mode** repeats the picture around itself and wraps strokes at the edges, for seamless tiles.
- View > **1x Preview** shows the picture at its real size in the right dock.
- Image > **Resize Canvas...** adds clear pixels around the picture or cuts it, around the anchor you choose; the pixels keep their size.
- Image > **Scale Image...** stretches or shrinks the whole picture: each new pixel copies the nearest old one (indices cannot be blended), so whole-number scales such as 2x or half keep the pixels even.
- Resize, scale, flip, rotate and crop work on every layer at once.

## Retro targets

A *target* is a real machine's screen mode, with its limits. PixelForge knows the **ZX Spectrum**: a 256 x 192 screen in its 15 colours (entries 0-7 normal, 8-15 bright; black is in both halves), where each 8 x 8 cell may show 2 colours (ink and paper), both normal or both bright. It also knows the **C64** hires bitmap: 320 x 200 in the machine's 16 colours (the Pepto palette, or Colodore if the document has it), where each 8 x 8 cell may show 2 colours, any two (the foreground and background the screen RAM keeps for it); and the C64 **multicolour** bitmap: 160 x 200 double-wide pixels, where each 4 x 8 cell may show 3 colours of its own besides the background colour, which the whole picture shares (the document's background colour: Palette > **Use Primary as Background**). The C64's **sprites** come in sheets of 1, 8, 32 or 64, eight to a row: a **hires sprite** is 24 x 21 pixels of one colour of its own; a **multicolour sprite** is 12 x 21 double-wide pixels of one colour of its own and two multicolours that every sprite of the sheet shares. In a sprite sheet the background colour (and clear pixels) is transparent, and which two colours are shared is worked out from the whole sheet, so a change in one sprite can break or mend another.

The **Amiga** has no cells: its limits are the number of colours its bitplanes give and its 4,096 colours (4 bits per channel). The original chip set (**Amiga OCS**) has **LowRes** (320 wide, 32 colours) and **HiRes** (640 wide, 16 colours), each also **Interlaced** (twice the lines), come in a PAL size (256 or 512 lines) and an NTSC one (200 or 400 lines). The palette is yours to choose: a new picture starts from DawnBringer's 32 or 16 colours, and every colour is kept to 4 bits per channel. A pixel using an entry past the mode's colours (entry 16 or above in HiRes) breaks it. **Extra Half-Brite** (and Extra Half-Brite Interlaced) is LowRes with 64 colours: you choose entries 0-31, and the machine makes 32-63 as the same colours at half brightness (entry 40 is entry 8 at half brightness). Those 32 cannot be edited: they change when their colour does, and move with it. The palette editor says which entry each is made from. Opening an Extra Half-Brite ILBM picture makes an Extra Half-Brite document. **HAM** (hold-and-modify, and HAM Interlaced) is LowRes showing up to 4,096 colours at once, with a catch: entries 0-15 are the **base colours**, and any other pixel must be the colour of the pixel to its left with only one of red, green or blue changed (a row starts from entry 0's colour). Your palette holds up to 256 colours; a pixel whose colour is neither a base colour nor one channel away from its left neighbour breaks the rule, and shows in the clash overlay like any clash. Strict mode refuses such strokes, and Image > Fix Clashes changes each broken pixel to the nearest colour it can reach, working rightwards. Converting a picture to HAM chooses its own palette (16 base colours and up to 240 more that the picture needs most), replacing yours, and does not dither. In HAM, View > Attribute View shows the **HAM Codes**: base colours white, pixels changing red, green or blue in that colour, pixels breaking the rule black. The later chip set (**Amiga ECS**) adds **Super-HiRes** and **Super-HiRes Interlaced**: 1280 wide (200 or 400 lines NTSC, 256 or 512 PAL), only 4 colours, and those from 64 (2 bits per channel); a new picture starts with black, two greys and white. Both chip sets are under Amiga in Image > Target. On the Amiga, File > **Export for Target...** writes a **Deluxe Paint ILBM** (.iff) as the machine keeps it: the screen mode (so Deluxe Paint and viewers open it in the right resolution, PAL or NTSC), the mode's number of bitplanes, its colour registers at 4 bits per channel (in Extra Half-Brite only entries 0-31: the machine makes the rest; in HAM the 16 base colours, the pixels written as HAM codes) and the cycle ranges. Clear pixels are written as the background colour. It tells you what Deluxe Paint cannot show: Smooth ranges cycle as Step there, and palette blending is left out. Import Picture opens an Amiga ILBM in the mode it was saved in, when its size is one of the mode's. A HAM picture showing more than 256 colours is reduced to 256 and opens without its target, since it no longer keeps to HAM; HAM8 pictures (AGA machines) cannot be opened. On the Amiga, View > **Attribute View** shows the **Bitplanes**: each pixel's palette index as a grey (entry 0 black, the mode's last entry white), and in red any pixel using an entry the mode's planes cannot hold. View > **Choose Attribute View** shows one **Plane** at a time instead (white where the pixel's index has that bit). The status bar gives the index under the pointer and its bits, and how many entries the active layer really uses: "Sky: 23 of 32 entries, highest 30 (5 planes)" tells you the layer would fit in 5 planes, or with entries 0-15 only, in 4. A Super-HiRes picture is wider than most windows even at the smallest zoom: pan to see the rest, or turn off View > Aspect Correction.

The **PC** has **PC VGA**, with **Mode 13h**: 320×200 in 256 colours, its pixels a little taller than wide, and the "tweaked" modes programmers set up by hand for more lines, in the same 256 colours: **Mode X** (320×240, square pixels), **Tweaked 400** (320×400, pixels wider than tall) and **Tweaked 360** (360×480, wider still). With aspect correction on they show at the shape a 4:3 monitor gave them. **Mode 12h** is 640×480 with square pixels in only 16 colours, still chosen freely from the 262,144; a new picture starts from the 16 standard EGA colours. A pixel using entry 16 or above breaks it, and shows in the clash overlay; strict mode refuses it, and Image > Fix Clashes moves it to the nearest of the first 16. On the PC, File > **Export for Target...** writes:
  - a **Deluxe Paint LBM** (.lbm, the PBM kind Deluxe Paint IIe saves) in the 256-colour modes, with the cycle ranges. Import Picture opens such a file in its mode when its size is one of the 256-colour modes' (320×200 opens as Mode 13h). Its colours open as the VGA shows them: the top 6 bits of each 8-bit value, as Deluxe Paint loads them (Deluxe Paint Animation saves level 5 as 23, which opens as level 5 again);
  - a **Deluxe Paint II ILBM** (.lbm, the planar kind Deluxe Paint II saves: it cannot open the PBM kind) in Mode 13h (8 bitplanes, 256 colours) and Mode 12h (4 bitplanes, 16 colours), with up to 4 cycle ranges (Deluxe Paint II has no more; the export tells you when some are left out). In Mode 13h both Deluxe Paint files end in .lbm, so the export dialog has a **Format** choice; without it the PBM kind is written. Import Picture opens a Deluxe Paint II picture in its mode when only a PC could have made it: 320×200 in 256 colours (8 bitplanes) opens as Mode 13h, 640×480 in up to 16 colours as Mode 12h. A 320×200 picture of 16 colours or fewer opens without a target, since an Amiga makes the same files;
  - a **raw screen dump** (.raw) in every mode, the bytes of video memory as a program copies them in. Mode 13h is one byte per pixel (64,000 bytes). The tweaked modes are plane by plane: the pixels at x 0, 4, 8... first, then 1, 5, 9... Mode 12h is four bitplanes. Beside it goes a **.pal** of the same name: 768 bytes of red, green and blue from 0 to 63, as written to the VGA's colour registers. In Mode 12h the 16 colours sit in the registers the BIOS points them at, so a program can load all 768 bytes as they are;
  - a **PCX** in every mode: 256 colours, or 16 colours in four planes in Mode 12h. Programs that load the palette into the VGA (each value divided by 4) get your colours exactly.

Raw dumps and PCX keep no colour cycling; the export tells you so. The palette is yours to choose from 262,144 colours (6 bits per channel, as the VGA keeps them); a new picture starts from the BIOS default palette. There are no cells or other rules: any pixel may use any of the 256 entries, so only the palette is checked, and colours finer than 6 bits are rounded to them.

- File > **New...**: choose a **Target** to make a document for it, with the machine's size and palette.
- Image > **Target** sets or clears the target of the open document: choose **None**, or a machine (ZX Spectrum, C64, Amiga, PC) and then its screen mode. The machine of the document's target is marked with a dot. A picture that does not suit it yet is offered for **conversion**: it goes to full colour, is fitted to the screen (scale to fit, stretch, or crop and pad), keeping its proportions as they are seen: a photo fitted to the C64's multicolour screen, whose pixels are nearly twice as wide as tall, takes about half as many pixels across, so it is not stretched sideways, and every cell takes the colours that match its pixels best (on the Spectrum, the best ink and paper in one half), each pixel the nearest of them. **Dithering** (Ordered, a regular Bayer pattern; Floyd-Steinberg, a grainier one; or Checkerboard, selective) lets the few colours stand for more by mixing each cell's colours: an orange cell becomes red and yellow in a pattern. Patterns are planned for how pixels blend on screen at 1×, and each cell tries its few best colour choices and keeps the one that looks closest. **Checkerboard (selective)** dithers the way pixel artists do by hand: a colour between two near colours becomes a checkerboard of them (their half-and-half mix), so between two colours there are just three looks, one, the mix and the other. Colours close to one of the palette's stay flat, colours only very different colours could mix (a grey from black and white) take the nearest, and pixels at a sharp edge or next to a see-through one are never dithered, so silhouettes, outlines and text stay crisp. With dithering, **Prepare for dithering** (on unless you turn it off) shrinks the picture to the screen by averaging its pixels rather than copying every other one, and raises contrast by 20% and saturation by 10% before the colours are chosen. The palette becomes the machine's; where the palette is free (the Amiga, the PC), yours is kept, at the machine's colour depth, unless it has more entries than the mode shows: then new ones are chosen for the picture. With several layers, choose to flatten them into one or keep them: both show the same picture, but kept layers can break cells again when edited apart. **Set Target Only** leaves the pixels as they are (the canvas must already have the screen's size). One undo step. Converting with dithering can take a few seconds: a **Working** window says what is being done and how long it has taken, and the rest of PixelForge waits until it is done (importing a big picture does the same).
- View > **Clash Overlay** outlines in red and white each cell that breaks the target's limits. With the pointer over it, the status bar says what is wrong.
- Image > **Strict Mode** makes every tool skip pixels that would break a cell that is right. Cells already broken can still be painted, so you can mend them.
- Image > **Fix Clashes** mends the broken cells (only those the selection touches, if there is one): each keeps the colours most of its pixels show and the rest take the nearest of them. One undo step.
- View > **Attribute View** shows the picture as the machine keeps it. On the Spectrum, **Ink & Paper** (View > Choose Attribute View) draws each cell as its paper with its ink in a square in the middle (a checkerboard when the cell flashes); **Cell Colours** draws each cell's colours as bands, most used first. The status bar says the values of the cell under the pointer ("Ink 2, Paper 7, Bright 0, Flash 0"), as it does while the Attribute tool is chosen.
- The **Attribute** tool (A) paints attributes onto whole cells, as Spectrum paint programs do: each cell you click or drag over takes the primary colour as its ink and the secondary as its paper (the right button swaps them), and the pixels keep their shape. Its options choose what it paints: Ink and Paper can be left out (paint only the paper, say), and Bright and Flash can be kept, turned off or turned on. Choosing a bright colour makes the cell bright, unless Bright is set. Alt-click picks a cell's ink and paper as the primary and secondary colours. A cell that broke the rules comes out right. One undo step per stroke.
- File > **Export for Target...** writes a **.scr** screen (6,912 bytes: the bitmap and one attribute byte per cell), which emulators load as it is. Every cell must keep to the limits first (Image > **Fix Clashes**). File > **Import Picture...** opens a .scr as a Spectrum document, keeping every cell's ink, paper, BRIGHT and FLASH, so exporting it again gives the same file. (Only a cell whose ink and paper are the same colour loses its hidden pattern: no pixel can show it.)
- On the C64, File > **Export for Target...** writes an **Art Studio** hires picture (.art: the bitmap and the screen RAM, 9,009 bytes, loading at $2000), and Import Picture opens one, keeping every cell's foreground and background. Its attribute view is **Screen RAM** (Foreground and Background), and the Attribute tool paints them: foreground the primary colour, background the secondary.
- In C64 multicolour, File > **Export for Target...** writes a **Koala Painter** picture (.koa: bitmap, screen RAM, colour RAM and background, 10,003 bytes, loading at $6000), and Import Picture opens one, background colour included. The attribute view is **Screen & Colour RAM**: each cell's three colours in the places the C64 keeps them (Screen hi, Screen lo, Colour RAM), drawn as bands under the background's. View > **Choose Attribute View** also offers **Screen RAM** (Screen hi above, Screen lo below) and **Colour RAM** (the whole cell) alone. The Attribute tool paints through the view shown (with none shown, Screen & Colour RAM): its primary colour goes to the first place (Screen hi, or the Colour RAM in that view), the secondary to the second. Painting a place a colour the cell already has elsewhere moves the colour there and leaves the pixels as they are, so you can choose which colours go in the colour RAM without redrawing (the two places swap).
- In C64 sprite sheets, File > **Export for Target...** writes a **SpritePad** file (.spd, SpritePad 1.8 layout: the background and the two multicolours, then 64 bytes per sprite, its colour and multicolour flag in the last) or **Sprite blocks** (.bin: just the 64-byte sprites, for a program to include). Empty sprites at the end of the sheet are left out. Import Picture opens SpritePad files (.spd, .spr, including later SpritePad versions: their sprites and colours, not tiles or animations), choosing the smallest sheet that holds them. The attribute view is **Sprite Colour(s)**: each sprite's own colour, then the shared multicolours, which show the same in every sprite and cannot be painted; the Attribute tool paints the sprite colour with the primary colour.
- PixelForge keeps each cell's ink and paper with the document, as the Spectrum does. The pixels say which colours a cell shows; the kept ink and paper say which of them is the ink, and keep the ink of a cell that is all paper (it shows when the cell flashes). A cell nobody has given an ink or paper takes the colour most of its pixels show as its paper.
- Image > **Toggle Flash** makes the cells the selection touches **flash**, as the Spectrum's FLASH does: ink and paper swap every 0.32 seconds (16 frames at 50 Hz). Choose it again to stop them (when every touched cell already flashes); the Attribute tool can set FLASH too. The canvas flashes while colour cycling is on and follows the playback bar, so you can step through it; with cycling off, cells hold still. A cell of one colour flashes to its kept ink, and not at all until it has one. Flashing, ink and paper are kept in the document; flips and rotations take them along, while resizing and scaling clear them. One undo step.

Limits are checked on the picture as it is exported: shown layers only, Reference layers left out, clear pixels showing the background colour. Fixes are written to the layer that shows each pixel; locked and Text layers are left as they are.

## Files, import and export

**Documents** (`.pforge`) keep everything: layers, palettes, ranges, blending, text and embedded fonts.

**File > Import Picture...** opens PNG, GIF, ILBM (IFF/LBM, with its colour cycling), BMP, PCX, JPG, WebP and TGA as a new document, and machine files as documents for their target: ZX Spectrum screens (.scr), C64 Art Studio hires pictures (.art, .aas), Koala Painter multicolour pictures (.koa, .kla) and SpritePad sprites (.spd, .spr) (see [Retro targets](#retro-targets)). A picture with more than 256 colours goes through a dialog that maps it to the current palette or makes a new one, with or without dithering (Ordered, Floyd-Steinberg, or Checkerboard (selective), described under Retro targets), and shows the result before and after. **Scale** shrinks the picture first, averaging the pixels it merges, so dithering works at the size the picture will be seen. With dithering, **Prepare for dithering** (on unless you turn it off) gets the picture ready the way artists do by hand before reducing colours: soft, see-through edges become hard ones in the shape's own colour (anti-aliased edges otherwise bring in-between shades that take palette entries and dither into fringes), and contrast goes up 20% and saturation 10%, so the few colours keep edges readable instead of muddying the mid-tones. The palette is chosen for the picture as prepared, and the Before preview shows it so. An animated GIF can bring every frame as a layer.

| File > | Makes |
| --- | --- |
| Export Picture... | PNG, GIF, ILBM (keeping the cycling when it can), BMP or PCX, with the palette |
| Export Truecolour PNG... | The picture as it looks now, in full colour |
| Export Layers as PNG... | One PNG per layer |
| Export Animated GIF... | One full loop of cycling and blending |
| Export Sprite Strip... and Sprite Grid... | The loop's frames in one PNG, plus a JSON file with their places and times |
| Export for Godot... | A scene for the Godot engine that cycles in the game exactly as here |
| Export for Target... | The picture in the target machine's own format: a ZX Spectrum .scr screen, a C64 Art Studio hires picture (.art), Koala Painter multicolour picture (.koa), SpritePad sprites (.spd) or raw sprite blocks (.bin), an Amiga Deluxe Paint ILBM (.iff), or on the PC a Deluxe Paint LBM or Deluxe Paint II ILBM (.lbm), raw screen dump (.raw with its .pal) or PCX |

Exports leave out hidden layers and Reference layers. When a format cannot keep something (Smooth cycling, palette blending, transparency in a full palette), PixelForge says so and offers a choice before writing.

## Preferences

Edit > **Preferences...** (Ctrl+,):

| Page | Settings |
| --- | --- |
| Interface | Theme (Retro or Dark), the pixel font on or off, UI scale, the Screen Recording warning (macOS) |
| Canvas | Pixel grid colour, cell grid size and colour |
| Editing | Undo memory per document, autosave interval |
| Input | Trackpad scroll speed |
| Shortcuts | The keys of every command |

Changes show at once; **OK** keeps them, **Cancel** puts everything back.

**Changing a key:** on the Shortcuts page, pick a command, click **Set Key...** and press the new key. If another command has that key, PixelForge says which one; **Use Here** moves it. **Default** and **All Defaults** put the original keys back. Help > **Keyboard Shortcuts...** lists the keys you have now.

## Saving and safety

- The window title shows a `*` while there are unsaved changes.
- Closing the window, New, Open and Import ask first: **Save**, **Don't Save** or **Cancel**.
- PixelForge **autosaves** your work every 2 minutes (Preferences > Editing; 0 turns it off). Autosaves are only for crashes: they are removed when you save or quit normally.
- If PixelForge closes without saving, the next start offers the autosaved work: **Restore** opens it as unsaved changes, **Delete** throws it away, **Later** asks again next time.
- File > **Open Recent** lists the last 10 documents and pictures.

Undo (Ctrl+Z) and Redo (Ctrl+Shift+Z or Ctrl+Y) work for every change to the picture, its palettes, ranges and layers. Very long histories forget their oldest steps past the undo memory set in Preferences.

## Shortcuts

| Command | Keys |
| --- | --- |
| File > New | Ctrl+N |
| File > Open | Ctrl+O |
| File > Save | Ctrl+S |
| File > Save As | Ctrl+Shift+S |
| Edit > Undo | Ctrl+Z |
| Edit > Redo | Ctrl+Shift+Z, Ctrl+Y |
| Edit > Cut | Ctrl+X |
| Edit > Copy | Ctrl+C |
| Edit > Paste | Ctrl+V |
| Edit > Delete | Delete, Backspace |
| Edit > Preferences | Ctrl+, |
| Edit > Brush > Make Brush from Selection | Ctrl+B |
| Select > Select All | Ctrl+A |
| Select > Deselect | Ctrl+D |
| Select > Invert Selection | Ctrl+Shift+I |
| Select > Drop Floating Pixels | Enter |
| Help > PixelForge Manual | F1 |
| Tools > Pencil | B |
| Tools > Line | L |
| Tools > Box | R |
| Tools > Ellipse | O |
| Tools > Fill | G |
| Tools > Eraser | E |
| Tools > Select by Colour | W |
| Tools > Move | M |
| Tools > Text | T |
| Tools > Eyedropper | I |
| Tools > Attribute | A |
| Palette > Swap Primary and Secondary | X |
| Playback > Colour Cycling On/Off | Tab |
| Canvas > Cancel Stroke or Floating Pixels | Escape |

While drawing: **Shift** and **Alt** change the shape tools (see [Tools](#tools)); **Alt** with a painting tool picks a colour; **Space** + drag pans.

## Troubleshooting

**macOS says the app cannot be opened.** PixelForge is not signed yet. Open System Settings > Privacy & Security and click **Open Anyway** next to PixelForge. See the README.txt that came with the app.

**Windows says it protected your PC.** Click **More info**, then **Run anyway**.

**Nothing moves when I add a range.** Check that cycling is on (Tab, or the first button of the playback bar), that the layer's cycling switch is on, that the range is switched on, and that the picture uses the range's entries.

**Painting does nothing.** The layer may be locked, alpha-locked, a Reference layer, or there is a selection elsewhere (Select > Deselect).

**The eyedropper does not pick colours from the screen (macOS).** PixelForge needs the Screen Recording permission: System Settings > Privacy & Security > Screen & System Audio Recording, turn PixelForge on, then restart PixelForge. Started from the Godot editor, the permission is Godot's.

**The text looks blurry.** The pixel font is sharpest at 100 % and 200 % UI scale (Preferences > Interface).

**Where are my settings?** In PixelForge's user folder: `~/Library/Application Support/Godot/app_userdata/PixelForge` on macOS, `%APPDATA%\Godot\app_userdata\PixelForge` on Windows, `~/.local/share/godot/app_userdata/PixelForge` on Linux. The autosaves are in its `autosave` folder.
