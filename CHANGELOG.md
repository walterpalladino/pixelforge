# Changelog

What changed in each release of PixelForge. The Build workflow takes a release's notes from its section here.

## 0.1.0

The first release: a palette-based pixel art editor in the spirit of Deluxe Paint, with colour cycling and the screen modes of real machines.

### Painting and colour

- Every pixel holds a palette index: palettes of 2 to 256 entries at 2, 3, 4, 6 or 8 bits per channel.
- Pencil, line, box, ellipse, fill, eraser, select by colour, move, text and eyedropper tools, with solid, dither and spray styles, dithered and range-gradient fills, symmetry and pixel-perfect lines.
- Selections with cut, copy and paste (the system clipboard too), flip, rotate and crop.
- Up to 32 layers, with Reference layers, locks and Text layers that keep their font.
- The palette editor: moving entries with or without the pixels, gradients, sorting, merging duplicates, finding unused entries, colour ramps, and **Reduce**, which removes the entries the picture misses least.
- Built-in palettes (Game Boy, CGA, ZX Spectrum, C64, EGA, PICO-8, DB16, DB32, Amstrad CPC, NES, VGA) and palette files (`.pal`, `.gpl`, `.hex`, `.act`).

### Colour cycling

- Up to 8 ranges per document or per layer: forward, reverse or ping-pong, stepped or smooth.
- Playback, pause and scrubbing, and palette blending over time (day to night).

### Retro targets

- ZX Spectrum, Commodore 64 (hires, multicolour, sprites), Amiga OCS and ECS (LowRes to Super-HiRes, Extra Half-Brite, HAM; PAL and NTSC) and PC VGA (Mode 13h, Mode X, 320×400, 360×480, Mode 12h).
- A clash overlay, strict mode, Fix Clashes, attribute views, and conversion of any picture to a target with dithering (Ordered, Floyd-Steinberg or a selective checkerboard), planned for how pixels blend on screen.
- Native files: `.scr`; Art Studio, Koala Painter and SpritePad; Deluxe Paint ILBM; Deluxe Paint LBM and ILBM, PCX and raw VGA dumps. They open again as documents for their target, and were checked in emulators and in Deluxe Paint II and Deluxe Paint Animation.

### Files

- Import PNG, GIF, ILBM (with its colour cycling), BMP, PCX, JPG, WebP and TGA; pictures with more than 256 colours are reduced, with or without dithering.
- Export pictures (PNG, GIF, ILBM, BMP, PCX), animated GIFs, sprite strips and grids with frame timing, truecolour PNGs, one PNG per layer, and a Godot scene that cycles as in the editor.
- The `.pforge` document format, version 6 (described in docs/FILE_FORMAT.md).

### Around the editor

- Retro and Dark themes inspired by Deluxe Paint, a pixel font, 100 % or 200 % UI scale, and every key rebindable.
- Undo for every change within a memory budget you set; autosave with crash recovery.
- Slow jobs (converting to a target, importing a big picture) show a Working window instead of freezing.
- The manual is in the app under Help (F1).

### Known limits

- The apps are not signed: each archive's README.txt says how to open them the first time.
- On macOS, the colour picker's eyedropper needs the Screen Recording permission; PixelForge warns once.
