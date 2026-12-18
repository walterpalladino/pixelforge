# PixelForge GDD

Dec 14, 2026 · @Walter

## Overview & vision

PixelForge is a desktop pixel-art editor built in Godot 4.8 for indexed-colour images at low and medium resolutions. Its core feature is palette cycling set per layer and rendered by shader, so animated layers never change their pixel data. It brings the Deluxe Paint workflow (fixed palette, colour cycling, single-key tools) together with modern layers and file formats. Later it adds the hard constraints of the ZX Spectrum, the Commodore 64 and the Amiga's screen modes.

**Design pillars**

- **Indexed first.** Every pixel is a palette index. The palette is the only source of colour.
- **Cycling is a layer property.** Any layer can animate its own palette ranges without affecting other layers.
- **Honest output.** What the canvas shows is what exports, frame for frame.
- **Keyboard-fast.** Single-key tools, modifier keys for constraints, no modal dialogs while drawing.

**Out of scope for v1:** truecolour painting, frame-by-frame animation, blend modes other than normal, mobile builds.

## Platform & technical baseline

The app targets Godot 4.8 stable ([released 10 Dec 2026](https://phoronix.com/news/Godot-4.8-Released)) on desktop, with all drawing done on the CPU and all display done by one palette shader.

| Item | Decision |
| --- | --- |
| Engine | Godot 4.8 stable |
| Language | GDScript with explicit static typing: no `:=`, no bare `var`, no `Variant` |
| Renderer | Compatibility (OpenGL 3.3 / ES 3.0). The palette shader uses nothing Forward+-specific, and this renderer has the broadest desktop support |
| Platforms | Windows, Linux, macOS |
| Window | 1280×720 minimum, resizable, HiDPI-aware UI scale |
| Filtering | Nearest everywhere, no mipmaps, integer zoom on the canvas |
| Pixel storage | `Image` in `FORMAT_RG8` per layer, uploaded to an `ImageTexture` on change |
| Project file | Custom `.pforge` zip container via `ZIPPacker` / `ZIPReader` |
| Tests | GUT or GdUnit4 for raster algorithms, codecs and the document model |

Drawing on the CPU keeps every operation exact and testable. Uploading a 640×480 RG8 texture is about 600 KB, cheap enough to do once per stroke segment.

## Canvas & resolutions

A document is a fixed-size indexed image from 8×8 up to 1280×1280 (raised from 1024 for Amiga ECS Super-HiRes, M7-16), created from a preset or a custom size. Pixel aspect ratio (PAR) is a display setting only: the data is always a square grid.

| Preset | Size | PAR (w:h) | Group |
| --- | --- | --- | --- |
| C64 multicolour | 160×200 | ≈ 1.87 (double-wide) | Low |
| ZX Spectrum | 256×192 | 1.0 | Low |
| C64 hires | 320×200 | ≈ 0.94 | Low |
| VGA mode 13h / Amiga NTSC lowres | 320×200 | 0.83 (tall) | Low |
| Amiga PAL lowres | 320×256 | 1.07 | Low |
| QVGA | 320×240 | 1.0 | Low |
| 16:9 low | 320×180, 384×216 | 1.0 | Low |
| EGA / CGA hires | 640×200 | 0.42 (tall) | Medium |
| Amiga hires interlaced | 640×400 | 0.83 (tall) | Medium |
| VGA | 640×480 | 1.0 | Medium |
| 16:9 medium | 640×360 | 1.0 | Medium |
| SVGA / XGA | 800×600, 1024×768 | 1.0 | Medium |

- **Zoom:** integer 1× to 32×, mouse wheel around the cursor, pan with Space or middle mouse.
- **Aspect correction:** on by default for presets with non-square pixels. It stretches one axis on screen to show the true shape and can be switched off. A 1× preview window always shows the corrected image.
- **Grids:** pixel grid from 4× zoom, optional cell grid (8×8, 4×8, 16×16 or custom) for tiles and retro targets.
- **Canvas ops:** resize with anchor, crop to selection, flip and rotate 90° (whole document).

**Tile mode:** strokes wrap around the canvas edges, and a 3×3 preview shows the image repeated so seams are visible while drawing.

## Palette system

Each document owns one palette of 2 to 256 entries, and every layer stores indices into it. A **locked** (fixed) palette cannot be edited, which guarantees the image stays valid for a platform palette.

- **Data:** `Palette` resource with a `PackedColorArray`, a name, a `locked` flag and a channel bit depth.
- **GPU:** a 256×1 RGBA8 `ImageTexture` shared by every layer material, rebuilt on any palette edit.
- **Bit depth:** edits can snap to 3, 4, 6 or 8 bits per channel (for example 4 bits for Amiga OCS, 6 bits for VGA).

**Built-in palettes**

| Palette | Colours | Notes |
| --- | --- | --- |
| Game Boy | 4 | Green DMG shades |
| CGA mode 4 | 4 | Palette 1, high intensity |
| ZX Spectrum | 16 | 15 unique colours; black appears in both banks |
| Commodore 64 | 16 | Pepto and Colodore both included, chosen per document |
| EGA default | 16 |  |
| PICO-8 | 16 |  |
| DawnBringer | 16 / 32 | DB16, DB32 |
| Amstrad CPC | 27 |  |
| NES | 54 | Usable entries of the 2C02 palette |
| VGA default | 256 | Mode 13h startup palette |

**Palette operations**

- Edit an entry in RGB, HSV or hex.
- Swap or move entries in two modes: **reorder only** (pixels keep their index, so the image changes) or **reorder and remap** (pixels follow their colour, so the image looks the same).
- Spread a gradient between two entries (RGB or OKLab interpolation).
- Find unused entries, merge duplicates, sort by hue or luminance (with remap).
- Import and export: JASC `.pal`, GIMP `.gpl`, Lospec `.hex`, Adobe `.act`, and "palette from image".

**Ramp editor:** builds a colour ramp into a run of entries from a base colour, a step count and a hue shift per step (warmer highlights, cooler shadows). Ramps are the natural input for cycle ranges and range gradient fills.

## Layers

Each layer stores an RG8 image: **R = palette index, G = coverage** (0 transparent, 255 opaque). This keeps all 256 palette entries usable, instead of giving up one entry as the "transparent colour".

Coverage is binary: a pixel is fully opaque or fully transparent, and layers have no partial opacity. Exports to formats without transparency ask for a fill index (see Import & export).

| Property | Type | Notes |
| --- | --- | --- |
| `name` | `String` |  |
| `kind` | enum | Pixel, Text or Reference |
| `visible` | `bool` | Alt-click shows this layer alone |
| `locked` | `bool` | Blocks all edits |
| `alpha_lock` | `bool` | Paint only where coverage is already 255 |
| `use_document_ranges` | `bool` | Use the document's cycle ranges instead of the layer's own |
| `cycle_ranges` | `Array[CycleRange]` | Up to 8; see Palette animation |
| `cycling_enabled` | `bool` | Turns this layer's animation on or off |

**Layer kinds**

- **Pixel:** the normal indexed layer described above.
- **Text:** keeps its string, font, size, spacing and position, and re-rasterizes into its RG8 image whenever they change. It can be converted to a Pixel layer at any time.
- **Reference:** a truecolour image to trace over. It has a display-only opacity slider, is never exported, and tools cannot paint on it.

* **Operations:** add, duplicate, delete, reorder (drag), merge down, flatten visible, rename.
* **Limits:** 32 layers. A 640×480 layer uses 600 KB, so 32 layers is about 19 MB.
* **Display:** each layer is a `TextureRect` under a `CanvasView` node, with its own `ShaderMaterial` instance (per-layer uniforms) and the shared palette texture. Child order is the stacking order.
* **Composite for export:** done on the CPU, evaluating each layer's cycle offsets at a given time `t`, so exports match the screen exactly.

## Palette animation (colour cycling)

A cycle range rotates which palette colour a run of indices displays. It is applied per layer inside the shader, so pixel data never changes while animating and two layers can cycle the same indices differently.

**CycleRange fields**

| Field | Type | Range | Notes |
| --- | --- | --- | --- |
| `start_index` | `int` | 0–255 | First index in the range |
| `end_index` | `int` | start–255 | Last index, inclusive |
| `speed` | `float` | 0.1–60 steps/s | One step moves every colour one slot |
| `direction` | enum | Forward, Reverse, Ping-pong |  |
| `active` | `bool` |  | Disable without deleting |

Ranges also have a **mode**: Step (classic, one colour slot per step) or Smooth (blends from the current colour to the next across each step, on screen).

**Document-level ranges.** The document has its own set of up to 8 ranges that matches Deluxe Paint and ILBM exactly. Each layer either uses this set (`use_document_ranges`) or its own ranges. ILBM import fills the document set and ILBM export writes it.

**Palette blending (time of day).** A document can hold several named palettes (for example Day, Dusk, Night) on a blend timeline. The shader mixes the current and the next palette by a blend factor from `CycleClock`, on top of cycling.

**Rule.** A pixel with index `i` inside `[start, end]` shows `palette[start + (i − start + offset) mod len]`, where `len = end − start + 1`. When ranges in one layer overlap, the first one wins and the range editor flags the overlap.

**Timing.** A `CycleClock` autoload owns one document time `t`. It can play, pause, step a frame and scrub. Each frame it computes an integer `offset` per range on the CPU and passes it to the shader. The shader does not use `TIME`, so pause, scrub and export all produce identical frames.

```gdscript
static func compute_offset(r: CycleRange, t: float) -> int:
	var count: int = r.end_index - r.start_index + 1
	if count <= 1 or r.speed <= 0.0:
		return 0
	var steps: int = int(floor(t * r.speed))
	match r.direction:
		CycleRange.Direction.FORWARD:
			return posmod(-steps, count)
		CycleRange.Direction.REVERSE:
			return posmod(steps, count)
		_:
			var period: int = 2 * (count - 1)
			var k: int = posmod(steps, period)
			var pos: int = k if k < count else period - k
			return posmod(-pos, count)
```

For Smooth ranges the clock also passes the offset of the next step and the fractional part of `t * speed`; Step ranges get a fraction of 0.

**Layer shader (sketch)**

```glsl
shader_type canvas_item;

const int MAX_RANGES = 8;

uniform sampler2D palette_a : filter_nearest; // current palette, 256x1
uniform sampler2D palette_b : filter_nearest; // next palette (time of day)
uniform float palette_blend : hint_range(0.0, 1.0) = 0.0;
uniform int range_count = 0;
uniform int range_start[MAX_RANGES];
uniform int range_end[MAX_RANGES];
uniform int range_offset[MAX_RANGES];      // 0..len-1, from CycleClock
uniform int range_next_offset[MAX_RANGES]; // offset of the next step
uniform float range_frac[MAX_RANGES];      // 0 for Step ranges

vec4 lookup(int idx) {
	vec4 a = texelFetch(palette_a, ivec2(idx, 0), 0);
	vec4 b = texelFetch(palette_b, ivec2(idx, 0), 0);
	return mix(a, b, palette_blend);
}

int shift(int idx, int start, int len, int offset) {
	return start + (idx - start + offset) % len;
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	ivec2 px = min(ivec2(UV * vec2(size)), size - ivec2(1));
	vec2 s = texelFetch(TEXTURE, px, 0).rg;
	if (s.g < 0.5) {
		discard;
	}
	int idx = int(round(s.r * 255.0));
	vec4 color = lookup(idx);
	for (int i = 0; i < MAX_RANGES; i++) {
		if (i >= range_count) {
			break;
		}
		if (idx >= range_start[i] && idx <= range_end[i]) {
			int len = range_end[i] - range_start[i] + 1;
			int cur = shift(idx, range_start[i], len, range_offset[i]);
			int nxt = shift(idx, range_start[i], len, range_next_offset[i]);
			color = mix(lookup(cur), lookup(nxt), range_frac[i]);
			break;
		}
	}
	COLOR = color;
}
```

**Editor behaviour**

- **Tab** toggles cycling for the whole document, as in Deluxe Paint. Each layer also has its own on/off switch.
- The palette strip shows each range of the selected layer as a bracket over its swatches. Drag a bracket's ends to change it.
- Tools always write and pick **raw** indices, never the colour currently displayed. Drawing while cycling is allowed.
- **Loop length.** A range loops every `len / speed` seconds (ping-pong: `2(len − 1) / speed`). The document loop is the least common multiple of all active ranges, capped at 600 frames for export, with a warning when capped.
- **Export.** GIF and sprite-sheet export bake frames. ILBM export writes native `CRNG` chunks when all layers use compatible ranges; otherwise it warns and offers to bake.
- **Indexed exports** cannot hold Smooth blends or palette blending exactly: Smooth ranges export as Step, and blending exports one chosen palette or baked frames, each with a warning.

## Tools

Nine tools make up the v1 core. Left mouse paints with the primary index, right mouse with the secondary. Every tool respects the selection mask, layer lock and alpha lock.

| Tool | Key | Options | Notes |
| --- | --- | --- | --- |
| Pencil | B | Size 1–32 px; shape square, round, diamond or custom brush; style solid, ordered dither (checker, Bayer 2×2, Bayer 4×4) or spray; pixel-perfect | Dither mixes primary and secondary. Pixel-perfect removes L-shaped corners on 1 px strokes |
| Line | L | Same brush size, shape and style as Pencil | Shift snaps to clean pixel ratios (horizontal, vertical, 1:1, 1:2, 1:3) |
| Box | R | Outline, filled, or filled with an outline in the secondary index; line width = brush size | Shift = square, Alt = from centre |
| Ellipse | O | Outline or filled; line width = brush size | Integer rasterizer that handles even sizes (Zingl's bounding-box algorithm). Shift = circle, Alt = from centre |
| Fill | G | Solid, dither pattern, or range gradient (dithered linear or radial gradient across a palette range); contiguous or global | Range gradient pairs with cycling for water and skies |
| Eraser | E | Same size and shape options as Pencil; "erase only primary index" mode | Sets coverage to 0 |
| Eyedropper | I, or Alt with any tool | Left click picks primary, right click picks secondary | Picks the raw index, never the cycled colour on screen |
| Select by colour | W | Contiguous or global; tolerance in index steps (0 = exact, n = ±n indices); Shift add, Alt subtract, Shift+Alt intersect | Tolerance by index range picks up a whole colour ramp or cycle range |
| Text | T | Font, size in px, letter and line spacing, optional outline in secondary index; output: rasterize or Text layer | Rasterize writes pixels when Enter commits. Text layer keeps the text editable (see Layers) |

**Selection actions:** move (lifts to a floating selection), cut, copy, paste, delete, fill, replace index, flip, rotate 90°, and "make brush" for the Pencil's custom shape. The mask is 1-bit and shown with marching ants.

**Custom brush:** "make brush" captures the selection, including transparent pixels, as a stamp. The brush can be flipped, rotated 90° and doubled or halved in size, and drawn with Pencil, Line, Box and Ellipse.

**Symmetry:** horizontal, vertical or both, around a movable axis. It applies to Pencil, Line, Eraser, Box, Ellipse and Fill.

**Text rendering**

1. Fonts come from the built-in pixel font and Sans, system fonts, user TTF/OTF files, or bitmap fonts (BMFont `.fnt` or an image grid). User font files are embedded in the document.
2. Antialiasing, hinting and subpixel positioning are turned off on the font.
3. Each glyph is read straight from Godot's `TextServer` glyph pages (image-grid fonts from their picture), with no scene and no GPU round trip, so text renders the same in headless tests.
4. Each pixel with coverage at or above 50% becomes the primary index. Nothing else is written, so no stray colours enter the palette.

**Algorithms:** Bresenham lines between stroke samples (no gaps at speed), scanline flood fill for selection, 1-bit brush stamps cached per size and shape. Each one has unit tests.

## Import & export

Indexed formats need custom codecs, because Godot's `Image` loaders turn indexed files into RGBA and lose the palette order. Truecolour formats use the built-in loaders plus a quantizer.

| Format | Import | Export | Implementation |
| --- | --- | --- | --- |
| `.pforge` (native) | Yes | Yes | Zip: `document.json`, palette, raw RG8 layers, cycle ranges, thumbnail |
| PNG indexed | Yes, palette order kept | Yes (`PLTE` + `tRNS`) | Custom chunk reader/writer; zlib via `PackedByteArray.compress` / `decompress` in DEFLATE mode (zlib stream; a unit test checks the header against PNG's requirements) |
| PNG RGBA | Yes (quantize) | Yes, flattened or per layer | `Image.load` / `save_png` |
| GIF | Yes, first frame or all frames | Static, or animated with cycling baked | Custom LZW decoder and encoder |
| ILBM / IFF (Deluxe Paint) | Yes, including `CRNG` / `CCRT` cycle ranges | Yes, with `CRNG` | Custom; ByteRun1 compression |
| BMP 8-bit | Yes | Yes | Custom |
| PCX 8-bit | Yes | Yes | Custom; RLE |
| JPG, WebP, TGA | Yes (quantize) | No | `Image.load` |
| Sprite sheet | No | Yes, cycle frames as a PNG strip or grid | Uses the export compositor |
| Palette files | Yes | Yes | `.pal`, `.gpl`, `.hex`, `.act` |

**Transparency on export.** Before saving to a format that cannot keep transparent pixels, a warning appears with a fill index picker (default: the document's background index). This applies to BMP, PCX, the Spectrum and C64 formats, and to GIF or indexed PNG when all 256 entries are in use and no slot is free for transparency.

**Godot asset export** writes the index texture (RG8 PNG), each palette as a 256×1 PNG, the layer shader, and a ready `.tres` ShaderMaterial with the cycle ranges, plus a small `CycleClock` script so the art animates in a Godot game.

**Truecolour import dialog**

- **Map to current palette:** nearest colour in OKLab. Dithering none, ordered (Bayer 4×4) or Floyd–Steinberg.
- **Generate palette:** median cut to N colours (2–256), optionally keeping locked entries.
- Live before/after preview, and the choice of a new document or a new layer.

## UI & UX

One main window with fixed docks around a central canvas; every action has a rebindable shortcut.

- **Top:** menu bar (File, Edit, Image, Layer, Palette, Select, View, Help).
- **Left:** toolbox in two icon columns, with the active tool's options panel below it.
- **Centre:** canvas with zoom, pan, grids and the floating selection or text overlay.
- **Right:** layers panel (visibility, lock, alpha lock, cycling switch), the cycle-range editor for the selected layer, and a 1× preview with aspect correction.
- **Bottom:** palette strip with primary and secondary swatches and range brackets; playback controls for cycling (play, pause, step, scrub).
- **Status bar:** cursor x,y, index and RGB under the cursor, zoom, selection size.

**Undo and safety**

- Command pattern: one command per stroke or operation, storing the dirty rectangle's bytes before and after.
- At least 100 undo steps, limited by a memory budget (default 256 MB).
- Autosave to `user://autosave/` every 2 minutes, plus crash recovery on start.
- Recent files list; confirmation before closing unsaved documents.

**Look:** an Amiga-era retro theme by default, in the spirit of Deluxe Paint (light grey bars, black workspace, 1-px outlines, pixel font and 1-bit pixel-art icons, all our own art); a dark theme as an option; UI scale 100–200%.

## Architecture

*Diagram: Tools edit the model; the palette shader only displays it (Layered architecture · 4 layers)*

Tools never touch the GPU: they change RG8 images and the palette through commands, and each LayerView only uploads and displays them. Services are plain GDScript classes with no scene dependencies, so rasterizers and codecs are unit-tested in isolation.

## Retro targets: ZX Spectrum, C64 & Amiga (later)

A **target profile** adds hard limits to a document: resolution, a locked palette, per-cell colour limits and native exporters. Profiles come after v1 and are built as plug-in modules, so more machines (CPC, MSX, Amiga AGA) can follow.

| Target | Mode | Size | Cell constraint | Native export |
| --- | --- | --- | --- | --- |
| ZX Spectrum | Screen | 256×192 | 8×8 cell: 1 ink + 1 paper, shared BRIGHT bit; FLASH swaps ink and paper every 16 frames | `.scr` (6,912 bytes: 6,144 bitmap + 768 attributes) |
| C64 | Hires bitmap | 320×200 | 8×8 cell: 2 of 16 colours | Art Studio, raw bitmap + screen RAM |
| C64 | Multicolour bitmap | 160×200, double-wide pixels | 4×8 cell: 3 free colours + 1 global background | Koala (10,003 bytes) |
| C64 | Sprites | 24×21 hires / 12×21 multicolour | 1 colour, or 1 own + 2 shared multicolours | 64-byte sprite blocks |
| Amiga OCS | LowRes / LowRes Interlaced | 320×256 / 320×512 PAL, 320×200 / 320×400 NTSC | No cells: 32 colours (5 planes) of 4,096; Extra Half-Brite 64 (32 derived); HAM6 as a stretch goal | ILBM with `CAMG` and `CRNG` |
| Amiga OCS | HiRes / HiRes Interlaced | 640×256 / 640×512 PAL, 640×200 / 640×400 NTSC | No cells: 16 colours (4 planes) of 4,096 | ILBM with `CAMG` and `CRNG` |
| Amiga ECS | Super-HiRes / Super-HiRes Interlaced | 1280×256 / 1280×512 PAL, 1280×200 / 1280×400 NTSC | No cells: 4 colours (2 planes) of 64 (2 bits per channel) | ILBM with `CAMG` and `CRNG` |

**Profile features**

- **Clash overlay:** cells that break the rule are outlined in red as you draw.
- **Strict mode:** tools refuse to write a colour that would break the current cell.
- **Auto-fix:** pick the best colours per cell by pixel count, then remap the rest to the nearest allowed colour.
- **Attribute view:** show and edit the Spectrum ink/paper/bright layer or the C64 screen and colour RAM directly; on the Amiga, a bitplane view.
- **Flash preview:** the Spectrum FLASH attribute reuses the cycling clock, so it animates on the canvas.
- **Round trip:** exported files can be checked by loading them in an emulator.

## Proposed extra features (for review)

These ideas are not in the original brief. Set the Decision column to keep, defer or drop each one; effort is S (days), M (1–2 weeks) or L (a month or more).

| Idea | Why it fits | Effort | Decision |
| --- | --- | --- | --- |
| Line tool (L) | Straight lines with the current brush; basic for pixel work | S | Accept |
| Flood fill (G) | Fill with solid or dither pattern, contiguous or global | S | Accept |
| Eyedropper (I, or Alt-click) | Picks the raw index under the cursor | S | Accept |
| Custom brush from selection | Deluxe Paint's signature feature: stamp, flip, double size | M | Accept |
| Symmetry drawing | Mirror strokes horizontally, vertically or both | S | Accept |
| Range gradient fill | Dithered gradient across a palette range; pairs with cycling for water and skies | M | Accept |
| Palette blending (time of day) | Blend between two palettes over time, on top of cycling, for day-to-night scenes | M | Accept |
| Smooth cycle mode | Interpolates between steps on screen only, for softer cycling | S | Accept |
| Tile mode | Wrap-around drawing with a 3×3 seamless preview | M | Accept |
| Reference layer | Truecolour image to trace over, adjustable opacity, never exported | S | Accept |
| Godot asset export | Index texture, palette PNG and a ready `.tres` ShaderMaterial with the cycling shader, for use in Godot games | M | Accept |
| Frame animation + onion skin | Frame-by-frame sprites alongside cycling | L | Later |
| CRT preview shader | Scanlines and curvature in the preview window only | S | Later |
| Ramp editor | Build colour ramps with hue shifting into a palette range | M | Accept |
| Deluxe Paint keymap preset | Optional classic key layout for users coming from DPaint | S | Later |
| Reduce colours | Remove N entries from a finished image and remap to the nearest kept colour | S | Later |
| Headless batch export | Convert `.pforge` files to PNG or GIF from the command line | S | Later |
| Lospec palette browser | Download palettes by name from Lospec | S | Later |

## Milestones

Eight milestones in order, then a later list; each ends with a gate that must pass before the next starts.

1. **M0 Foundations:** project skeleton, document model, RG8 layers, palette texture and layer shader, canvas zoom and pan, 1 px pencil, undo, `.pforge` save and load.
   - Gate: draw, save, reload and get byte-identical layers.
2. **M1 Drawing tools:** pencil sizes, shapes and dither styles, line, box, ellipse, fill (solid, dither, range gradient), eraser, eyedropper, symmetry, tile mode.
   - Gate: unit tests for every rasterizer pass.
3. **M2 Layers & palette:** full layers panel, Reference layers, palette editor with reorder and remap, ramp editor, built-in palettes, palette file import and export.
4. **M3 Palette animation:** CycleRange editor, document-level and layer ranges, Step and Smooth modes, palette blending, `CycleClock`, Tab toggle, playback controls.
   - Gate: pause and scrub show identical frames to playback.
5. **M4 Selection, brushes & text:** select by colour with modifiers, floating selection, selection actions, custom brush, text tool with rasterize and Text layers.
6. **M5 Import & export:** indexed PNG, GIF (static and animated), BMP, PCX, ILBM with `CRNG`, Godot asset export, truecolour import with quantizing, transparency fill warning.
   - Gate: every format round-trips through the app without changing a pixel or palette entry.
7. **M6 Polish & release:** shortcut editor, autosave and recovery, preferences, packaged builds for Windows, Linux and macOS.
8. **M7 Retro targets:** ZX Spectrum profile first, then C64 hires, multicolour and sprites, then the Amiga screen modes (OCS, Super-HiRes from ECS).
9. **Later:** frame animation with onion skin, CRT preview shader, Deluxe Paint keymap, reduce colours, headless batch export, Lospec palette browser.

## Design decisions

| Topic | Decision |
| --- | --- |
| Name | PixelForge |
| Transparency | Per-pixel coverage in RG8, all 256 entries usable. Exports without transparency warn and ask for a fill index |
| Cycle ranges | Up to 8 per layer, plus a document-level set of 8 that matches Deluxe Paint and ILBM |
| Layer opacity | None: every pixel is fully opaque or fully transparent (Reference layers excepted, display only) |
| Maximum size | 1280×1280, which covers 1024×768 and Amiga Super-HiRes 1280×512 |
| Text | Both: rasterize on commit, or an editable Text layer |
| C64 palette | Pepto and Colodore both included, chosen per document |
| Aspect correction | On by default for presets with non-square pixels |

## Sources

- [Godot 4.8 release coverage, Phoronix](https://phoronix.com/news/Godot-4.8-Released)
