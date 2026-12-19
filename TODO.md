# PixelForge — TODO

Task list derived from [PixelForge GDD](resources/docs/PixelForge%20GDD.md) (Dec 14, 2026).
Engine: Godot 4.8 stable (`GODOT_BIN` in [.claude/settings.json](.claude/settings.json), verified `4.8.stable.official.6b1d9928d`).

Tasks are grouped by the GDD milestones (M0–M7, then Later). Each milestone ends with a **gate** that must pass before the next starts.
Task IDs (`M1-07`) are for cross-referencing in commits and issues.

**Coding rules (apply to every task):** GDScript with explicit static typing — no `:=`, no bare `var`, no `Variant`. Services are plain GDScript classes with no scene dependencies. Tools never touch the GPU; they change RG8 images and the palette only through commands.

---

## Decisions

- [x] **D-01 Test framework: GdUnit4.** TweenVision (same author, same typing rules) already uses GdUnit4 6.2.3 with a headless runner, JUnit/HTML reports, golden-image tests and a code-rules suite. Reusing that setup is cheaper than starting with GUT, and GdUnit4 has typed asserts, scene runners and mocking.
- [x] **D-02 Folder layout: TweenVision's layered layout**, adapted. A code-rules test enforces it: each layer may use only the layers below it, and `core/model`, `core/raster` and `core/io` may not use Nodes, which fits the GDD rule that services have no scene dependencies.

  | Folder | Contents | May use |
  | --- | --- | --- |
  | `core/model/` | Document, Layer, Palette, CycleRange, SelectionMask, BrushStamp | nothing |
  | `core/raster/` | Line, brush, dither, box, ellipse, flood fill, gradient, symmetry, wrap, quantizer, OKLab, cycle maths, compositor | model |
  | `core/io/` | `.pforge`, image codecs, palette codecs, JSON reader/writer, migrations | model |
  | `core/export/` | GIF animation, sprite sheet, Godot asset export (frames from the compositor) | model, raster, io |
  | `core/view/` | Layer shader, LayerView, CanvasView, palette texture | model, raster |
  | `core/targets/` | M7 retro target profiles (plug-in modules) | model, raster, io |
  | `editor/` | Tools, commands, undo stack, selection, clipboard, session, CycleClock | core |
  | `ui/` | Main screen, docks, panels, dialogs, theme, actions/shortcuts, settings, autosave | everything |
  | `assets/` | Built-in palettes, fonts, icons, cursors | |
  | `tests/unit`, `tests/support`, `tests/data`, `tests/golden` | Suites, builders and rigs, sample files, approved images | |
  | `tools/` | `run_tests.sh`, `check_scripts.gd`, build scripts | |
  | `resources/docs/` | GDD (add a `.gdignore`) | |

- [x] **D-03 `.pforge` `document.json` schema: kept open for the whole project.** It starts in M0 with a `format_version` field and a `MigrationChain` (port from TweenVision). Rule for every format change: raise the version, add a migration step, and add a file saved in the old version to `tests/data`. Each milestone that adds data (cycle ranges, palette blending, Text layers, target profiles) updates the schema under that rule.
  - Closed for 0.1.0 (2026-12-19): **format 6** is frozen with this release. Every saved field was checked against the model (document, palettes, blend, cycle ranges, layers, Text styles, embedded fonts, Reference pictures, target and its per-cell flags and colours). Selections, brushes and view settings belong to the session and preferences, not the file.
  - `docs/FILE_FORMAT.md` describes the archive, every field of `document.json`, the pixel bytes, the version history and the rule for changing the format.
  - `tests/data/v6_release.pforge` uses every feature of format 6, made once by `tools/make_format_fixture.gd` (which never replaces a file). test_document_file.gd opens it and checks every field, and checks that saving it again writes the same document.json and pixels while the format is 6.
  - The rule still holds for the next format: raise the version, add a migration step, update docs/FILE_FORMAT.md, keep every frozen file opening, and freeze a file of the new format with its release.
- [x] **D-04 Pixel UI font: reuse TweenVision's `tweenvision8.png`** (8×8 image-grid font, imported with Godot's `font_data_image` importer, 16×13 grid, Latin-1 plus some UI symbols). It is based on font8x8 (Daniel Hepper / Marcel Sondaar, IBM VGA fonts), which is **public domain**; ship `font8x8-LICENSE.txt` alongside it and list it in the licences dialog. It is also the first built-in bitmap font for the Text tool.
- [x] **D-05 Fonts in `.pforge`:** a Text layer stores a **font reference plus a fallback**:
  - Built-in fonts (the pixel font and Godot's default Sans) are stored by id.
  - System fonts are stored by family name. If the font is missing on another machine, the layer keeps its last rasterized pixels and warns; it re-rasterizes with the default font only when the user edits the text.
  - User TTF/OTF and BMFont files are **embedded** in the zip under `fonts/` (deduplicated by hash), so the document opens the same everywhere. The licence of the user's fonts is their responsibility; mention it in the Save dialog the first time.
  - The last rasterized RG8 image of every Text layer is always saved, so the document looks right even when no font can be loaded.
- [x] **D-06 Look: Amiga-era retro theme, inspired by Deluxe Paint** (reference screenshots in `resources/deluxe_paint/`). Decided 2026-12-14:
  - The retro theme is the **default**; the dark theme stays as an option in Preferences.
  - **Keep PixelForge's docks** (toolbox and options left, layers and cycle editor right, palette strip and playback at the bottom), restyled; do not move to Deluxe Paint's single right-hand column.
  - Style: light grey menu and title bars, black workspace around the canvas, 1-px black outlines with light/dark edges, square corners, no gradients, the pixel UI font (D-04) at whole-number scales, inverted highlight for the selected tool and menu item, 1-bit pixel-art icons.
  - Icons and art are **our own**, drawn in that spirit; nothing is copied from Deluxe Paint (names, icons, fonts or screens).
  - Done in its own section (Retro look, below) **before the M3 editor UI**, so the many new panels of M3–M4 are built in the final style instead of being restyled later.

---

## Reuse from TweenVision

TweenVision (`../tweenvision`, MIT, same author, Godot 4.7, same static-typing rules) already has many of the pieces PixelForge needs. "Port" means copy, then adapt to PixelForge's model (RG8 instead of LA8, 256 colours at 8 bits per channel instead of 32 at 4 bits, PixelForge's naming). Check every ported file against Godot 4.8.

| TweenVision file | Use in PixelForge | Task |
| --- | --- | --- |
| `addons/gdUnit4/`, `tools/run_tests.sh`, `tools/check_scripts.gd` | Test setup, headless runner, compile check of every script | M0-06, M0-07 |
| `tests/unit/test_code_rules.gd` | Code rules: no `Variant` outside the JSON reader, no Nodes in the lower layers, layer dependencies | M0-05 |
| `tests/support/golden.gd` | Golden-image comparisons (rasterizers, shader vs compositor) | M1-G, M3-G |
| `project.godot` `[debug]` warnings set to error | Turns the typing rules into compile errors | M0-01 |
| `core/io/json_reader.gd`, `json_writer.gd` | Typed, range-checked `document.json` I/O | M0-28, M0-29 |
| `core/io/migration_chain.gd` | `.pforge` version upgrades | D-03 |
| `core/io/movie_file.gd` | ZIP container pattern (entries, thumbnail) for `.pforge` | M0-28, M0-29 |
| `core/engine/thumbnail.gd` | Document thumbnail | M0-28 |
| `core/model/index_image.gd` | Indexed image helpers (switch from LA8 to RG8) | M0-09, M0-13 |
| `core/view/indexed_canvas.gd` / `.gdshader`, `tools/check_palette_shader.gd` | Starting point for LayerView and the palette shader, plus a shader check against the palette | M0-15 to M0-17 |
| `editor/command_stack.gd` | Undo/redo with a weight budget and saved-state tracking | M0-25, M0-26 |
| `core/engine/scanline_rasterizer.gd` | Bresenham lines and scanline fill | M1-07, M1-11, M1-13 |
| `core/engine/pattern_set.gd` | Ideas for dither and fill pattern tiles anchored to the canvas origin | M1-09 |
| `core/engine/palette_cycler.gd`, `step_clock.gd`, `core/model/cycle_range.gd` | Reference for CycleRange and CycleClock. The GDD model differs (direction enum, Smooth mode, per layer, shader-based), so adapt rather than copy | M3-01, M3-02 |
| `core/io/iff_form.gd`, `ilbm_reader.gd`, `tests/support/ilbm_builder.gd` | IFF chunk parser, ByteRun1, ILBM test builder. Extend from 5 to 8 bitplanes and add `CRNG`/`CCRT` and a writer | M5-06, M5-07 |
| `core/io/color_picture.gd`, `picture_file.gd` | PNG/BMP/IFF picture loading into a colour table | M5-03, M5-08, M5-10 |
| `core/export/gif_exporter.gd` | LZW GIF encoder (widen from 5-bit to 8-bit codes) | M5-05 |
| `core/export/sprite_exporter.gd`, `exporter.gd`, `export_job.gd` | Sprite sheet + JSON, exporter base and background export job | M5-11 |
| `core/io/palette_file.gd`, `editor/palette_editor.gd` | Palette file and palette-editing session patterns | M2-06, M2-17 to M2-20 |
| `core/engine/text_font.gd`, `text_layout.gd`, `text_drawer.gd` | Text rasterizing through `TextServer`: glyphs are thresholded to 1-bit, with built-in plus system fonts, fallback for missing glyphs, and bold/italic | M4-12 to M4-17 |
| `editor/clipboard.gd` | Clipboard pattern that outlives the document | M4-08 |
| `ui/actions.gd` | Action registry with keys, for menus and shortcuts | M6-05, M6-06 |
| `ui/app_settings.gd` | Preferences and recent files | M6-07, M6-11 |
| `ui/autosave.gd` | Autosave every 120 s, keeps 5 copies, recovery marker | M6-09, M6-10 |
| `ui/cursors.gd`, `ui/theme/app_theme.gd`, `ui/dialogs/licenses_dialog.gd` | Scaled cursors, theme recolouring, licences dialog | M6-07, M6-08, M6-16 |
| `ui/dialogs/progress_dialog.gd`, `form_dialog.gd`, `number_dialog.gd` | Generic dialogs | M5, M6 |
| `export_presets.cfg`, `tools/build_all.sh`, `packaging/` | Desktop export presets, build script, Linux `.desktop`/MIME, Windows file association | M6-13, M6-14 |

---

## M0 — Foundations

### Project setup
- [x] **M0-01** Switch the renderer from Forward+ to **Compatibility** (`project.godot` currently has `"Forward Plus"`; GDD requires OpenGL 3.3 / ES 3.0). Copy TweenVision's `[debug]` settings that make untyped, inferred and unsafe declarations errors.
- [x] **M0-02** Remove the unneeded 3D physics setting (Jolt) and the untracked `new_script.gd` placeholder if not needed.
- [x] **M0-03** Window settings: 1280×720 minimum size, resizable, HiDPI-aware (`allow_hidpi`), stretch mode suited to an editor UI (`disabled` + manual UI scale rather than `canvas_items`).
- [x] **M0-04** Default texture filter = Nearest, mipmaps off, project-wide.
- [x] **M0-05** Create the folder layout (D-02), add `.gdignore` to `resources/`, and port `test_code_rules.gd` with PixelForge's layer table.
- [x] **M0-06** Copy `addons/gdUnit4` from TweenVision, enable the plugin, and confirm it works on Godot 4.8 (update GdUnit4 if not).
- [x] **M0-07** Port `tools/run_tests.sh` and `tools/check_scripts.gd` (import, compile every script, run tests headless, reports in `reports/`, non-zero exit on failure). Add `reports/` to `.gitignore`.

### Document model
- [x] **M0-08** `Palette` resource: `PackedColorArray colors` (2–256), `name`, `locked`, `bit_depth` (3/4/6/8).
- [x] **M0-09** `Layer` model: `name`, `kind` (Pixel/Text/Reference), `visible`, `locked`, `alpha_lock`, `use_document_ranges`, `cycle_ranges: Array[CycleRange]` (max 8), `cycling_enabled`, `image: Image` (`FORMAT_RG8`, R = index, G = coverage 0/255).
- [x] **M0-10** `CycleRange` model: `start_index`, `end_index`, `speed` (0.1–60), `direction` (Forward/Reverse/Ping-pong), `mode` (Step/Smooth), `active`; validation/clamping.
- [x] **M0-11** `Document` model: size (8×8 to 1024×1024), PAR, preset id, palette(s), layers (max 32), document cycle ranges (max 8), background index, primary/secondary index, dirty flag, file path.
- [x] **M0-12** Signals on the model for changes (layer pixels changed + dirty rect, palette changed, layer list changed, ranges changed).
- [x] **M0-13** Pixel access helpers: `get_index(x,y)`, `get_coverage(x,y)`, `set_pixel(x,y,index,coverage)` respecting `locked` and `alpha_lock`.
- [x] **M0-14** Unit tests for the model (limits, validation, RG8 encoding).

### Rendering
- [x] **M0-15** Palette GPU texture: 256×1 RGBA8 `ImageTexture` shared by all layer materials; rebuilt on any palette edit.
- [x] **M0-16** Layer shader (`canvas_item`) per the GDD sketch: RG8 sample, discard when coverage < 0.5, palette lookup via `texelFetch` (cycling uniforms present but zero in M0).
- [x] **M0-17** `LayerView` (`TextureRect`) with its own `ShaderMaterial` instance; uploads the RG8 `Image` to an `ImageTexture` on change (once per stroke segment, `update()` not recreate).
- [x] **M0-18** `CanvasView` node: child order = stacking order; syncs with the document's layer list.
- [x] **M0-19** Canvas checkerboard background for transparent areas.

### Canvas navigation
- [x] **M0-20** Integer zoom 1×–32×; mouse wheel zooms around the cursor.
- [x] **M0-21** Pan with Space+drag and middle mouse.
- [x] **M0-22** Screen ↔ document coordinate conversion (accounting for zoom, pan and later PAR).

### First tool, commands, undo
- [x] **M0-23** `Tool` base class / tool manager (input dispatch, primary = LMB, secondary = RMB, active tool switching by key).
- [x] **M0-24** Pencil 1 px with Bresenham interpolation between stroke samples (no gaps at speed).
- [x] **M0-25** Command pattern: `Command` base, `PixelCommand` storing dirty-rect bytes before/after, one command per stroke.
- [x] **M0-26** `UndoStack`: undo/redo, ≥100 steps, memory budget (default 256 MB) trimming oldest entries.
- [x] **M0-27** Ctrl/Cmd+Z, Ctrl/Cmd+Shift+Z (and Ctrl+Y) shortcuts.

### Native file format
- [x] **M0-28** `.pforge` writer via `ZIPPacker`: `document.json`, palette data, raw RG8 layer bytes, cycle ranges, thumbnail PNG.
- [x] **M0-29** `.pforge` reader via `ZIPReader` with format-version check and error reporting.
- [x] **M0-30** New document dialog (presets + custom size) — minimal version; full preset list in M1/M2.
- [x] **M0-31** Minimal File menu: New, Open, Save, Save As.

### Gate M0
- [x] **M0-G** Automated test: draw → save → reload → layers are byte-identical (and palette identical).

---

## M1 — Drawing tools

### Canvas & resolutions (from GDD "Canvas & resolutions")
- [x] **M1-01** Full preset list (C64 multicolour/hires, ZX Spectrum, VGA 13h/Amiga NTSC, Amiga PAL, QVGA, 16:9 low, EGA/CGA hires, Amiga hires interlaced, VGA, 16:9 medium, SVGA/XGA) with sizes, PAR and Low/Medium group.
- [x] **M1-02** Aspect correction: stretch one axis on screen by PAR; on by default for non-square presets; toggle in View menu.
- [x] **M1-03** Pixel grid (visible from 4× zoom).
- [x] **M1-04** Cell grid: 8×8, 4×8, 16×16, custom; toggle and colour.
- [x] **M1-05** Canvas ops: resize with anchor (9-point), flip H/V, rotate 90° CW/CCW (whole document), all undoable. (Crop to selection lands in M4.)
- [x] **M1-06** Tile mode: strokes wrap at canvas edges; 3×3 repeated preview.

### Raster services (pure GDScript, unit-tested)
- [x] **M1-07** Bresenham line rasterizer.
- [x] **M1-08** Brush shapes: square, round, diamond, sizes 1–32; 1-bit stamps cached per size and shape.
- [x] **M1-09** Dither patterns: checker, Bayer 2×2, Bayer 4×4 (mix primary/secondary); spray style.
- [x] **M1-10** Pixel-perfect filter for 1 px strokes (remove L-shaped corners).
- [x] **M1-11** Rectangle rasterizer: outline, filled, filled + outline in secondary; line width = brush size.
- [x] **M1-12** Ellipse rasterizer: Zingl's bounding-box integer algorithm (handles even sizes), outline/filled, line width = brush size.
- [x] **M1-13** Scanline flood fill: contiguous and global.
- [x] **M1-14** Range gradient fill: dithered linear and radial gradient across a palette range.
- [x] **M1-15** Symmetry transform: horizontal, vertical, both, around a movable axis.
- [x] **M1-16** Wrap-around coordinate mapping for tile mode.

### Tools
- [x] **M1-17** Pencil (B): size, shape, style (solid / ordered dither / spray), pixel-perfect.
- [x] **M1-18** Line (L): brush size/shape/style; Shift snaps to H, V, 1:1, 1:2, 1:3; live preview overlay.
- [x] **M1-19** Box (R): outline / filled / filled+outline; Shift = square, Alt = from centre.
- [x] **M1-20** Ellipse (O): outline / filled; Shift = circle, Alt = from centre.
- [x] **M1-21** Fill (G): solid, dither pattern, range gradient; contiguous/global.
- [x] **M1-22** Eraser (E): Pencil size/shape options; "erase only primary index"; sets coverage to 0.
- [x] **M1-23** Eyedropper (I, or Alt held with any tool): LMB → primary, RMB → secondary; raw index only.
- [x] **M1-24** All tools respect layer lock, alpha lock (and the selection mask once M4 lands).
- [x] **M1-25** Symmetry applies to Pencil, Line, Eraser, Box, Ellipse, Fill; movable axis handle on canvas.
- [x] **M1-26** Tool options panel per tool (left dock, below toolbox).
- [x] **M1-27** Brush cursor outline on canvas showing size/shape.

### Gate M1
- [x] **M1-G** Unit tests for every rasterizer (line, brushes, dither, pixel-perfect, box, ellipse incl. even sizes, flood fill, range gradient, symmetry, wrap) pass.

---

## M2 — Layers & palette

### Layers
- [x] **M2-01** Layer operations: add, duplicate, delete, reorder (drag), merge down, flatten visible, rename — all undoable.
- [x] **M2-02** 32-layer limit with UI feedback.
- [x] **M2-03** Layers panel: visibility, lock, alpha lock, cycling switch; Alt-click visibility = solo.
- [x] **M2-04** Reference layer: load truecolour image, display-only opacity slider, never exported, tools cannot paint on it.
- [x] **M2-05** Layer thumbnails in the panel.

### Palette core
- [x] **M2-06** Palette editor: edit entry in RGB, HSV and hex; respects `locked`.
- [x] **M2-07** Bit-depth snapping (3/4/6/8 bits per channel) on edits.
- [x] **M2-08** Swap/move entries: **reorder only** vs **reorder and remap** (remap updates every layer's indices).
- [x] **M2-09** Gradient spread between two entries (RGB and OKLab interpolation).
- [x] **M2-10** Find unused entries; merge duplicates (with remap); sort by hue or luminance (with remap).
- [x] **M2-11** Resize palette (2–256 entries).
- [x] **M2-12** All palette edits are undoable commands.
- [x] **M2-13** OKLab conversion utilities (shared with quantizer in M5) + tests.

### Ramp editor
- [x] **M2-14** Ramp editor: base colour, step count, hue shift per step (warm highlights / cool shadows), write into a run of entries; preview.

### Built-in palettes
- [x] **M2-15** Data files for: Game Boy (4), CGA mode 4 palette 1 high (4), ZX Spectrum (16), C64 Pepto (16), C64 Colodore (16), EGA default (16), PICO-8 (16), DB16, DB32, Amstrad CPC (27), NES 2C02 usable (54), VGA default mode 13h (256). *(Files are `assets/palettes/*.hex`, read with FileAccess: export presets must include `assets/palettes/*.hex` as non-resource files.)*
- [x] **M2-16** Palette chooser in New Document and Palette menu; C64 variant chosen per document.

### Palette files
- [x] **M2-17** Import/export JASC `.pal`.
- [x] **M2-18** Import/export GIMP `.gpl`.
- [x] **M2-19** Import/export Lospec `.hex`.
- [x] **M2-20** Import/export Adobe `.act`.
- [x] **M2-21** "Palette from image" (uses quantizer; may be finished in M5). *(Median cut in OKLab is done; M5-14 added keeping the palette's first entries.)*
- [x] **M2-22** Unit tests for each palette codec (round trip).

### Palette strip (bottom dock)
- [x] **M2-23** Palette strip with all swatches; LMB sets primary, RMB sets secondary; primary/secondary swatch display; swap key (X).

### Range gradient fill, hands-on (needs the palette strip)
- [x] **M2-24** Gradient guide on the canvas while dragging a range gradient fill: a line with markers from the first point (press) to the second (pointer), and the radius circle for radial gradients. Hidden on release or Esc.
- [x] **M2-25** Hands-on check in the app: pick the two ends of the range in the palette strip (primary = first index, secondary = last), fill linear and radial gradients by choosing two points, and confirm every index between the ends shows, none outside, right button reverses the run, symmetry and tile mode work. Add a test for anything that turns out wrong.

---

## M3 — Palette animation (colour cycling)

### Core
- [x] **M3-01** `CycleClock` autoload: owns document time `t`; play, pause, step frame, scrub. *(A node owned by the main screen rather than an autoload, so each test builds its own; the Godot asset export (M5-11) ships its own small clock.)*
- [x] **M3-02** `compute_offset(r, t)` exactly per the GDD (Forward, Reverse, Ping-pong) + unit tests.
- [x] **M3-03** Smooth mode: next-step offset and fractional part of `t * speed`; Step mode passes fraction 0.
- [x] **M3-04** Per-frame push of `range_count`, `range_start/end/offset/next_offset/frac` uniforms to each LayerView; shader never uses `TIME`.
- [x] **M3-05** Resolve effective ranges per layer: document ranges vs own ranges (`use_document_ranges`), skip inactive, respect `cycling_enabled` and the global toggle.
- [x] **M3-06** Overlap rule: first range wins; detect overlaps for the editor.
- [x] **M3-07** Loop length: `len/speed` (ping-pong `2(len−1)/speed`); document loop = LCM of active ranges, capped at 600 frames with a warning.

### Retro look (D-06; before the editor UI)
- [x] **M3-L1** App theme in code (port TweenVision's `ui/theme/app_theme.gd` pattern): light grey bars, black workspace, 1-px black outlines with light/dark bevel edges, square corners, no gradients, pixel UI font at whole-number scales; applied to the whole window and every dialog. No colours hard-coded outside the theme.
  - Done: `ui/theme/app_theme.gd` + `ui/theme/retro.tres` (ported from TweenVision, MIT), set on MainScreen so every dialog and menu inherits it; Retro default, Dark built from the same code. Flat 1-px outlines, no bevels yet. Hard-coded colours left on purpose: canvas overlays and the swatch/palette-grid markers, which sit over any colour and need fixed black-and-white contrast.
- [x] **M3-L2** Pixel-art icons (own art, 1-bit, 16×16 drawn at whole-number scales) for the current tools (pencil, line, box, ellipse, fill, eraser, eyedropper) and for symmetry, tile mode, undo and the layer buttons; toolbox as two icon columns with tooltips; selected tool shown inverted.
  - Done: `tools/make_icons.py` draws the art into `assets/icons/ui/` (tools 16×16; switches, layer buttons, symmetry, anchors, swap, move 12×10); `AppTheme.icon(id)` loads them. Undo, redo and tile mode buttons came with M6-04.
- [x] **M3-L3** Restyle the custom-drawn widgets to match: palette strip (1-px black gaps, primary/secondary pair), colour-pair swap button, layer rows and their V/L/A/C toggles, tool option rows, gradient guide and symmetry handles, brush cursor.
  - Done: palette strip with dark 1-px gaps and swap icon, layer rows (icon switches, active row uses the theme's selected look), symmetry options with icons. Gradient guide, symmetry handles and brush cursor keep their fixed high-contrast colours (they sit over artwork).
- [x] **M3-L4** Restyle the menu bar and dialogs (New Document, Palette editor, Ramp, Palette from Image, resize, cell size): text menus with inverted highlight, outlined buttons, retro sliders and option buttons.
  - Done: menu bar in a full-width Strip; ColorPicker shrunk through theme constants so the palette editor fits 640×360; status labels use theme text; palette-editor move and resize-anchor buttons use icons (the font has no arrow glyphs).
- [x] **M3-L5** Check: screenshots of the main screen and every dialog at 100% and 200% UI scale, reviewed against `resources/deluxe_paint/`; a test that every built control takes the app theme (no stray default styles).
  - Done: screenshots of the main screen and all six dialogs at 100% and 200%; `tests/unit/test_app_theme.gd` (10) checks every built control takes the theme, icons are present, and every label/button/option text has glyphs in the pixel font.
- [x] **M3-L6** Review bevels: Deluxe Paint-style edges for readability. Done 2026-12-19, confirmed by the user.
  - `AppTheme` turns each raised box (buttons, fields, panels with a 1-px border) into a 16×16 `StyleBoxTexture` (texture_margin 1), since StyleBoxFlat has one border colour. Retro: light top/left, its dark outline kept on right/bottom. Dark: its light outline kept on top/left, darker right/bottom (`light_edge()`, `dark_edge()`, `_BEVEL` 0.8).
  - Open menus (`PopupMenu`, `_FLAT`) stay flat: a bevel under the items hurt reading.
  - Windows filter textures linearly by default, which blurred the edges into a gradient. MainScreen sets every window's `canvas_item_default_texture_filter` to NEAREST (also windows added later).
  - The ColorPicker's mode tabs take the Button styles, and its link the menu ink (dark text on dark buttons in Dark).
  - Tests: tests/unit/test_app_theme.gd (raised buttons; picker tabs and link; every window NEAREST).

### Palette blending (time of day)
- [x] **M3-08** Multiple named palettes per document (e.g. Day, Dusk, Night) on a blend timeline.
  - Done: `PaletteBlend` (core/model): looping stops, each holding its palette `hold` s then fading `fade` s into the next (last fades back to the first); max 16 stops. Document owns it (`palette_blend`, `blend_changed`, `set_palettes()`); removing a palette drops its stops. Saved in .pforge format 2 (`palette_blend`; MigrationChain upgrades v1, `tests/data/v1_two_palettes.pforge`). Moves and sorts that remap pixels reorder same-size sibling palettes too, so blended palettes stay aligned.
- [x] **M3-09** `CycleClock` computes current/next palette + blend factor; shader mixes `palette_a`/`palette_b`.
  - Done: `PaletteBlend.sample(t)` on the CycleClock time (no separate clock); CanvasView keeps one PaletteTexture per palette and sets `palette_a`/`palette_b`/`palette_blend` per layer. Cycling off (Tab) shows the active palette alone. `CycleMath.loop_length()` includes the blend period. blending is now in whole numbers on GPU and CPU alike (see M3-16), so there is no rounding gap.
- [x] **M3-10** Blend timeline editor UI.
  - Done: Palette > Palette Blend… dialog: palette list (pick active, add copy, delete, rename), on/off, stop rows (palette, hold, fade, up/down/delete), loop length, timeline bar (click to scrub), time slider, Play/Pause. Every edit is one undo step (`PaletteSetCommand`).

### Editor UI
- [x] **M3-11** Cycle-range editor (right dock) for the selected layer and for the document set; add/remove (max 8), fields, mode, active; overlap flag.
  - Done: `ui/cycle_range_panel.gd` under the layers in the right dock. Edits the set the active layer animates with (its own, or the document set with "Use document ranges"); two lines per range (on/off, number, start, end, overlap "!", delete / speed, direction, mode, move). Every edit is one undo step (`RangesCommand`, `CycleRangeSet.assign()`); Add spans primary to secondary.
- [x] **M3-12** Range brackets over the palette strip; drag bracket ends to edit.
  - Done: brackets (black with white core, grey when inactive) along the top of the swatches; grab the top part of a range's first or last swatch and drag. Live preview, one undo step on release (`preview_range_bounds()` / `commit_range_edit()`). Lower in a swatch still picks colours.
- [x] **M3-13** Tab toggles cycling for the whole document; per-layer switch in the layers panel.
  - Done: Tab toggles `CycleClock.enabled` (taken in `_input` so focus navigation does not eat it, except in text fields and dialogs); also a toggle on the playback bar. Per-layer switch already in the layer rows.
- [x] **M3-14** Playback controls (bottom): play, pause, step, scrub slider, current time / loop length.
  - Done: `ui/playback_bar.gd` below the palette strip: cycling switch, rewind, step back, play/pause, step on, scrub over one loop, "time / loop" (loop = LCM of ranges in use and the palette blend; tooltip carries the rounded/capped warning).
- [x] **M3-15** Drawing while cycling: tools always write/pick raw indices (test with eyedropper).
  - Done: tools already wrote and picked raw indices; tested while cycling (pencil and eyedropper) and checked on screen that the canvas shows the cycled slot.

### CPU compositor
- [x] **M3-16** CPU export compositor: evaluates each layer's cycle offsets (and palette blend) at time `t`, composites visible non-Reference layers → RGBA or indexed image; must match the shader exactly.
  - Done: `core/raster/frame_compositor.gd` (`palette_at`, `layer_colors`, `layer_indices`, `rgba_at`, `indexed_at`, `warnings`). To match exactly, all blending (Smooth steps and palette blend) is whole-number on both sides: weights 0–256 computed on the CPU (`CycleMath.weight_of`), colours mixed as `(a·(256−w) + b·w + 128) >> 8` (`CycleMath.mix_channel`) in the shader and the compositor; shader uniforms are now `palette_weight` and `range_weight[]`. Checked on the GPU: 40 frames with Smooth, ping-pong, document ranges and a palette blend, 20 480 pixels, 0 different; `tools/check_layer_shader.gd` passes with no tolerance. About 17 ms per 320×200 three-layer RGBA frame.
- [x] **M3-17** Tests comparing compositor output to expected frames for each direction and mode.
  - Done: `tests/unit/test_frame_compositor.gd`: hand-worked frames for Forward, Reverse, Ping-pong, Smooth; stacking, hidden/Reference layers, switches, document set, overlaps, blend with cycling, indexed frames and warnings.

### Gate M3
- [x] **M3-G** Pause and scrub show frames identical to playback at the same `t` (automated capture comparison of viewport vs compositor).
  - Done: `tools/check_m3_gate.gd` (real screen; run with `GODOT_BIN=… tools/run_gpu_checks.sh`, which also runs `check_layer_shader.gd`). A 3-layer document with every direction and mode, overlaps, the document set, a hidden layer and a palette blend, drawn by CanvasView driven by CycleClock: 90 frames of real-time playback each equal FrameCompositor at their time; pausing and scrubbing back to every played time (shuffled) gives the same bits; 30 frame steps, rewind and cycling off match; the 120-frame loop really loops. 216 frames, 0 pixels different. Made to fail on purpose (shader rounding off by one): 117 frames caught, exit 1.

---

## M4 — Selection, brushes & text

### Selection
- [x] **M4-01** 1-bit selection mask model; marching-ants display.
  - Done: `core/model/selection_mask.gd` (one byte per pixel; masks are values: combine REPLACE/ADD/SUBTRACT/INTERSECT, invert, bounds, region, placed, flip, rotate). The session's `Selection` (`editor/selection.gd`) holds it, null for no selection; not saved with the document. Every selection change is an undo step (`SelectionCommand`, which also carries the pixel change made with it) but does not dirty the document. Canvas operations clear the selection. `core/view/selection_overlay.gd` draws the ants (edges merged into runs, black dashes over white, marching every 80 ms); edges are worked out again only when the mask changes, so dragging a float only moves them.
- [x] **M4-02** Select by colour (W): contiguous/global, tolerance in index steps (0 = exact, ±n); Shift add, Alt subtract, Shift+Alt intersect.
  - Done: `editor/tools/select_tool.gd` on `FloodFill.region()` over the active layer. `Tool.takes_alt()` stops Alt at the press from calling the eyedropper for this tool.
- [x] **M4-03** Select all / deselect / invert.
  - Done: Select menu and Ctrl+A / Ctrl+D / Ctrl+Shift+I. Inverting nothing selects everything.
- [x] **M4-04** All tools clip to the selection mask.
  - Done: `PixelStroke.mask`, set from the selection by every StrokeTool (Pencil, Line, Box, Ellipse, Fill, Eraser); block writes fall back to pixel writes while a mask is set.
- [x] **M4-05** Floating selection: move lifts pixels; commit / cancel.
  - Done: `editor/floating_selection.gd`. The float is drawn into the layer's own picture over what lies underneath (so it shows with the layer's palette and cycling, no extra view); only its opaque pixels paint. New **Move tool (M)** (not in the GDD's tool table, which names "move" only as a selection action): the first drag lifts, later drags move; with nothing selected it moves the whole layer. Enter (or Select > Drop) commits as one undo step and the selection follows the pixels; Esc or undo cancels. Pressing any tool but Move or the eyedropper, and every session operation, commits first. Lifting is refused on locked and alpha-locked layers. Pixels moved off the canvas are cut off.
- [x] **M4-06** Selection actions: cut, copy, paste (as floating), delete, fill, replace index, flip, rotate 90°.
  - Done: Edit menu (Cut/Copy/Paste Ctrl+X/C/V, Delete/Backspace, Fill Selection with Primary, Replace Secondary with Primary) and Select menu (flip H/V, rotate 90° both ways). Paste floats where the pixels were copied from (kept inside the canvas) and selects the Move tool. Delete, fill and replace go through a PixelStroke, so locks and alpha lock apply; replace works on the whole layer when nothing is selected. Flip/rotate transform the float in place, or lift, transform and commit as one step. Ctrl+X was unused (X alone swaps colours).
- [x] **M4-07** Crop document to selection.
  - Done: Image > Crop to Selection crops every layer to the selection's rectangle (one CanvasCommand). Refused below the 8×8 document minimum.
- [x] **M4-08** Internal clipboard (indices + coverage) and system clipboard image export (RGBA).
  - Done: `editor/clipboard.gd` (RG8 pixels, mask, origin) belongs to the session, so it survives opening another document. Godot 4.8 has no `DisplayServer.clipboard_set_image()`, so `ui/system_clipboard.gd` saves `user://clipboard.png` (palette colours, unselected and transparent pixels clear) and hands it to osascript (macOS), PowerShell (Windows) or wl-copy/xclip (Linux) in the background; skipped in headless runs. **Not yet checked by hand** on any platform's real clipboard.

### Custom brush
- [x] **M4-09** "Make brush" from selection (keeps transparent pixels) → stamp.
  - Done: `core/model/brush_stamp.gd` (RG8 indices + coverage; transparent and unselected pixels stay in the rectangle as holes that paint nothing; drawn point in the middle as for built-in brushes). Edit > Brush > Make Brush from Selection (Ctrl+B) captures the selection on the active layer, or the floating pixels, sets the shared brush's new **Custom** shape and picks the Pencil unless a brush tool is active. The brush is a setting, not an undo step, and is not saved with the document.
- [x] **M4-10** Brush transforms: flip H/V, rotate 90°, double / halve size.
  - Done: Edit > Brush menu, plus Use Built-in Brush (back to Square, the stamp kept). Double makes 2×2 blocks (sides up to 1024); halve takes each 2×2 block's first opaque pixel, so 1-pixel lines survive. No single-key shortcuts yet (DPaint's keys clash with X = swap colours; rebindable keys come with M6-05).
- [x] **M4-11** Custom brush usable by Pencil, Line, Box, Ellipse.
  - Done: Pencil and Line stamp the whole brush at every point (newest stamp on top). Box and Ellipse outlines stamp it along the 1-pixel border (`Shapes.rectangle_path()`, clockwise; `Shapes.ellipse_points()`); filled shapes ignore the brush, Filled + outline fills inside and then stamps. New "Colours" option (Pencil, Line): Own colours, or the button's index with the dither/spray style. Selection clipping, symmetry, locks and tile mode apply as for built-in brushes. The brush cursor shows the stamp's outline (`Tool.cursor_outline()`). The Eraser keeps the built-in shapes only. Tests in `tests/unit/test_custom_brush.gd` (also cover the brush-transform part of M4-18).

### Text
- [x] **M4-12** Font sources: built-in pixel font (D-04) and Godot Sans, system fonts, user TTF/OTF, BMFont `.fnt`, image-grid bitmap font. Embed user font files in `.pforge` (D-05).
  - Done: `TextStyle` (core/model) names its font as built-in id, system family or embedded id; `EmbeddedFont` (core/model) holds the files, id = SHA-256 of files and grid settings, so a font added twice is kept once. `FontImport` (core/io) reads .ttf/.otf/.ttc/.woff/.woff2, text/XML BMFont .fnt plus the page pictures it names (same folder only; binary .fnt refused), and .png grids (cell size asked in a dialog, first character 32). `FontLibrary` (editor) resolves a style to a font and caches it; BMFonts are written to `user://font_cache/<id>/` because Godot loads them only from files. Text tool > "Load font…". Missing letters come from Sans. **.pforge format 3**: `fonts` list and `fonts/<id>/<file>` entries, `text` on Text layers; MigrationChain step and `tests/data/v2_two_layers.pforge`. The D-05 licence note shows when the first font is embedded (not at Save).
- [x] **M4-13** Disable antialiasing, hinting, subpixel positioning on fonts.
  - Done: `TextFont.prepare()` on every dynamic font (also no mipmaps, no MSDF). The imported pixel font is a bitmap already and is left as it is.
- [x] **M4-14** Text rasterizer: coverage ≥ 50% → primary index, nothing else written. **Design note:** the GDD says to render in a `SubViewport` and read it back with `get_image()`. TweenVision's `TextFont` instead reads glyphs straight from `TextServer` and thresholds them on the CPU. That needs no scene and no GPU round trip, so it runs in headless tests and fits the layering rule. Recommended: port TweenVision's approach and update the GDD.
  - Done that way: `core/raster/text_font.gd` (ported from TweenVision, MIT; TextServer glyph pages, plus native image-grid fonts; bitmap fonts scale by whole factors) and `core/raster/text_rasterizer.gd` (lines break at "\n" only; letter and line spacing; 8-neighbour outline ring). GDD "Text rendering" updated.
- [x] **M4-14b** Missing-font handling: keep the stored pixels, show a warning, and fall back to the default font when the text is edited.
  - Done: opening a document reports each Text layer whose font is missing (and embedded fonts whose files are gone); the layer keeps its pixels. Editing it warns and draws with the pixel font, which the layer keeps only if the edit is committed.
- [x] **M4-15** Text tool (T): font, size px, letter/line spacing, optional outline in secondary; on-canvas text overlay while editing.
  - Done: `editor/tools/text_tool.gd`, `TextEditing`, session text API. Click to type; the right button swaps ink and outline. Keys while typing go to the text before any shortcut (letters, Backspace, Delete, Left/Right, Home/End, Shift+Enter for a new line; Ctrl/Cmd shortcuts and Tab pass on and commit like any operation). `core/view/text_overlay.gd` shows the text in palette colours (no cycling), its box and a blinking caret. Option changes while typing redraw it. New `ToolOption.action` kind for the "Load font…" button; option lists no longer widen the dock to their longest name.
- [x] **M4-16** Output mode: rasterize on Enter, or create a Text layer.
  - Done: Enter commits; Esc or undo cancels; any other tool or operation commits first. Rasterize paints through a PixelStroke (selection, locks and alpha lock apply) as one undo step; on a layer that cannot be painted the text becomes a Text layer instead of being lost.
- [x] **M4-17** Text layer: stores string, font, size, spacing, position; re-rasterizes on change; convert to Pixel layer.
  - Done: `Layer.text_style` (also the ink and outline indices). Clicking inside the active Text layer's text with the Text tool edits it, redrawn on the layer as you type; one undo step (`TextLayerCommand`). Layer > Convert Text to Pixel Layer. Known gap: canvas resize/crop/flip/rotate move a Text layer's pixels but not its text position, so editing it afterwards redraws it at the old place.
- [x] **M4-18** Tests for flood-fill selection, tolerance, mask ops and brush transforms.
  - Done: `tests/unit/test_selection_rules.gd` (19 tests) adds edge cases and invariants. Tolerance at the ends of the palette; transparent never matching index 0; contiguous stopping at the first pixel out of range; sides not corners; only the active layer sampled; tile-mode wrap; clicks off the canvas. Mask laws on seeded random masks (union count, invert twice, subtract = intersect with the inverse, masks are values, region/place round trip, four turns and two flips return home). Brush transforms on seeded random stamps (turns and flips return home, halve undoes double, odd sizes round up, MAX_SIDE limit, drawn point for even sizes, outline). The walk-throughs stay in `test_raster.gd` (FloodFill), `test_selection.gd` and `test_custom_brush.gd`.

---

## M5 — Import & export

### Codecs (custom, unit-tested)
- [x] **M5-01** PNG indexed reader: parse chunks, `PLTE`, `tRNS`, keep palette order; zlib via `PackedByteArray.decompress` (DEFLATE).
  - Done: `core/io/png_codec.gd` (`PngCodec`). Bit depths 1/2/4/8, all five row filters, Adam7, CRC checked (damage in an optional chunk is skipped). `tRNS` under half opacity makes pixels transparent (partial alpha warns); fully transparent entries at the end of `PLTE` are dropped, so the writer's transparency entry does not grow the palette. Other colour types go to `Image.load_png_from_buffer` and come back as truecolour. Picture value: `IndexedPicture` (RG8 + colours + ranges + aspect + delay); results: `PictureContents`; dispatch by first bytes: `PictureFile`.
- [x] **M5-02** PNG indexed writer: `PLTE` + `tRNS`, CRC32, zlib stream; test header meets PNG requirements.
  - Done: smallest bit depth for the palette, filter 0, one IDAT via `compress(DEFLATE)`. Tests check chunk order and CRCs, the zlib header (CM 8, CINFO ≤ 7, FCHECK, no dictionary) and the Adler-32 against the rows, and that Godot's own loader reads the file the same.
- [x] **M5-03** PNG RGBA import (via `Image.load`, then quantize) and export flattened or per layer (`save_png`).
  - Done: import in `editor/picture_import.gd` (`PictureImport`): exact colours when ≤ 256, else median cut to 256 (`Quantizer`), nearest in OKLab; alpha < 128 transparent. Export: File > Export Truecolour PNG (`FrameCompositor.rgba_at`, Smooth exact) and Export Layers as PNG (`name_01_Layer.png`, every Pixel/Text layer, hidden ones too). Exports use the clock's current time. The import dialog (mode, dithering, new layer) stays M5-15.
- [x] **M5-04** GIF LZW decoder: first frame or all frames.
  - Done: `core/io/gif_codec.gd` (`GifCodec`). Frames composed as viewers show them (rectangles, transparent index, disposal 1–3, interlace); local tables merged into one palette (nearest colour past 256, with a warning). All frames become layers (first visible, max 32); File > Import asks All Frames / First Frame Only.
- [x] **M5-05** GIF LZW encoder: static, and animated with cycling baked (frames from compositor, loop length + cap).
  - Done: encoder ported from TweenVision, widened to code sizes 2–8. `PictureExport.write_animated_gif()`: frames at 60/s over `CycleMath.loop_length()` (cap 600 with warning), one GIF frame per change, delays in hundredths, changes under 2/100 s dropped. Only changed rows are stored unless a frame has transparency (then whole frames, disposal 2). A `PIXFORGE1.0` application block keeps the palette's real length. Checked against ImageMagick frame by frame. Gap: 600 frames of 320×200 take ~6 s with no progress shown (TweenVision's background export job is the pattern for later).
- [x] **M5-06** ILBM/IFF reader: `BMHD`, `CMAP`, `BODY` (ByteRun1), `CRNG` / `CCRT` → document ranges.
  - Done: `core/io/ilbm_codec.gd` (`IlbmCodec`) + `iff_form.gd` (ported). 1–8 planes, EHB, PBM (chunky DPaint files), mask plane or transparent colour, 4-bit `CMAP` widened unless BMHD flag `CMAPOK`; HAM and 24-bit refused. Ranges (speed = rate × 60 / 16384, to 0.01) fill the document set; imported layers use it. `xAspect:yAspect` → pixel aspect.
- [x] **M5-07** ILBM/IFF writer with `CRNG`; warn and offer to bake when layer ranges are incompatible.
  - Done: ByteRun1, planes for the palette, mask plane for transparency (no entry spent), `CMAP` at its real length, `CRNG` per range over the uncycled picture, aspect as the closest byte ratio. `PictureExport.ilbm_cycling()`: compatible when every visible layer uses the document ranges, or all have equal effective ranges; Ping-pong is refused. Otherwise File > Export asks: Save Without Cycling (picture at the current time) or Export Animated GIF. Verified with ffmpeg's ILBM decoder.
- [x] **M5-08** BMP 8-bit reader/writer.
  - Done: `core/io/bmp_codec.gd`. Reads 1/4/8-bit, RLE4/RLE8 (skipped pixels transparent), top-down, OS/2 headers; 16–32-bit go to Godot as truecolour. Writes 8-bit uncompressed with `biClrUsed` = palette length.
- [x] **M5-09** PCX 8-bit reader/writer (RLE).
  - Done: `core/io/pcx_codec.gd`. Reads 8-bit (VGA palette), 1/2/4-bit and 4-plane EGA (header palette), 24-bit as truecolour. Writes 8-bit RLE; the palette's real length goes in the header filler ("PF" + count at byte 74). Note: ImageMagick reads its own 1-bit PCX inverted; PixelForge follows the file's palette, as ffmpeg does.
- [x] **M5-10** JPG, WebP, TGA import via `Image.load` + quantize.
  - Done: `PictureFile.read_bytes()` loads them with Godot's loaders, then `PictureImport.quantized()` (see M5-03). Pictures under 8 × 8 sit in the corner of an 8 × 8 canvas (warning); over 1024 are refused.
- [x] **M5-11** Sprite-sheet export: cycle frames as PNG strip or grid.
  - Done: `PictureExport.write_sprite_sheet()`, File > Export Sprite Strip / Sprite Grid: RGBA frames over the loop, unchanged frames joined, grid about square, max 16384 px a side (error suggests the grid), plus `name.json` (frame rects, `duration_ms`, `loop_ms`).

### Quantizing & truecolour import
- [x] **M5-12** Nearest-colour mapping in OKLab.
  - Done: `core/raster/color_mapper.gd` (`ColorMapper`). The palette is sorted by OKLab L and searched outward with pruning; ties go to the lowest index; results are cached per 24-bit colour. Alpha < 128 is transparent.
- [x] **M5-13** Dithering: none, ordered (Bayer 4×4), Floyd–Steinberg.
  - Done: both work in OKLab, the same space as the nearest search (diffusing sRGB error while matching in OKLab drifts). Ordered uses Knoll pattern plans (16 picks per colour, sorted by L, indexed by the Bayer 4×4 value), so colours already in the palette stay untouched. Floyd–Steinberg is serpentine, with the target clamped to the OKLab gamut box; transparent pixels take no error. Timing at 1024² with a heavy gradient: none 0.6 s, ordered 4.3 s, Floyd–Steinberg 6.5 s (320×200: about 0.2 s each).
- [x] **M5-14** Median cut to N colours (2–256), optionally keeping locked entries.
  - Done: `Quantizer.palette_for(picture, count, keep)`. Palettes have no per-entry locks (only the whole palette locks), so "locked entries" means keeping the current palette's first K entries. Kept entries come first; the rest come from the picture's exact colours when they fit, else from median cut on the bins no kept colour covers (within 0.02). New colours are sorted by lightness and snapped to the document's bit depth.
- [x] **M5-15** Truecolour import dialog: mode, dithering, live before/after preview, new document or new layer.
  - Done: `ui/dialogs/truecolor_import_dialog.gd`. File > Import sends truecolour files (PNG, JPG, WebP, TGA, 24-bit PCX) through it; Layer > Import Picture as Layer… sends any picture. Modes: map to the current palette, or generate (count, keep first N). The preview refreshes 0.15 s after the last change; pictures over 320×256 are previewed reduced and converted in full on Import. A new layer only adds colours after the palette's own entries; generating is off when the palette is locked or full. Layer import is one undo step (`editor/command_group.gd`, `CommandGroup`: palette growth plus the new layer), placed top-left, with a warning if cut off.

### Export behaviour
- [x] **M5-16** Transparency fill warning with fill-index picker (default: background index) for BMP, PCX, Spectrum/C64, and GIF/indexed PNG when all 256 entries are used.
  - Done: `PictureExport.fill_reason()` says beforehand when transparent pixels would be filled (BMP, PCX, or PNG/GIF with 256 entries; never ILBM, which has a mask plane). Export Picture and Export Animated GIF then open `ui/dialogs/export_choices_dialog.gd` (`ExportChoicesDialog`): the reason, and "Fill with index" (spin box with a swatch of that entry, default background index). The written file still warns which index filled them. Spectrum/C64 formats come with their exporters in M7 and will use the same check.
- [x] **M5-17** Smooth ranges export as Step, palette blending exports a chosen palette or baked frames — each with a warning.
  - Done: Smooth as Step warned already (FrameCompositor.warnings()). Palette blending: when it changes the colours (`PictureExport.blends()`: a timeline, or one stop on another palette), the same dialog asks for "Blended, as shown" (`PictureExport.BAKED`: each frame in the colours of its time; ILBM with cycling in those of the clock's time) or one of the document's palettes by name, which leaves the blend out (the animated GIF loop then leaves out the blend period too) and warns so. The fill row follows the choice, since palettes may differ in size. Truecolour exports (RGBA PNG, layer PNGs, sprite sheets) show the blend exactly and do not ask.
- [x] **M5-18** Reference layers excluded from all exports.
  - Done: the compositor skipped them already; `CycleMath.ranges_in_use()` now skips them too (a visible Reference layer's own ranges used to lengthen the GIF/sprite loop and could add a Smooth warning). `ilbm_cycling()` copes with no shown layers. `tests/unit/test_export_behaviour.gd` exports every kind with and without a visible Reference layer (picture, own Smooth ranges, indices in its RG8 image): same bytes, same warnings.

### Godot asset export
- [x] **M5-19** Write index texture (RG8 PNG), each palette as 256×1 PNG, the layer shader, a `.tres` ShaderMaterial with cycle ranges, and a small `CycleClock` script; verify it animates in a sample Godot project.
  - Done: `core/export/godot_export.gd` (`GodotExport`), File > Export for Godot… (pick the `.tscn` name; everything goes beside it, named after it). Ranges are per layer, so there is an index texture and a material per Pixel/Text layer (hidden ones too, as hidden sprites; Reference layers left out): `name_index_01_Layer.png` (RGB, red = index, green = coverage, blue 0), `name_layer_01_Layer.tres` (ShaderMaterial, `resource_local_to_scene`, uniforms at time 0, the layer's effective ranges in `metadata/cycle_ranges` as readable dictionaries), `name_palette_1_Day.png` per palette, `pixelforge_layer.gdshader` (the canvas shader's own code, `LayerView.SHADER`), `pixelforge_cycle_clock.gd`, and `name.tscn` (Node2D with the script, palette blend stops as exported properties, a Sprite2D per layer, pixel aspect as the root's x scale). Each PNG gets a `.import` (lossless, no mipmaps, no alpha-border fix, never VRAM) so Godot keeps the numbers exact; files refer to each other by relative path, so the folder can go anywhere in a game.
  - The game script (`assets/godot_export/pixelforge_cycle_clock.gd.txt`; a text asset, not a script of this project; export presets must include `assets/godot_export/*` like the palette `.hex` files) ports CycleMath's offsets, Smooth weights and PaletteBlend sampling: `time`, `playing`, `speed_scale`, `refresh()`. No class_name, so several exports can live in one game. It compiles with warnings as errors (tested).
  - Checked two ways: `tests/unit/test_godot_export.gd` loads the files back (PNGs standing in for Godot's import), runs the script and redoes the shader's sums on the CPU: 16 times, equal to FrameCompositor. `tools/check_godot_export.gd` (in `run_gpu_checks.sh`) makes a new game project, exports into it, lets Godot import it, renders the scene on the GPU: 16 frames, 1280 pixels, 0 different, and it plays on its own. Made to fail on purpose (Forward turned the wrong way): 160 pixels caught, exit 1.

### Gate M5
- [x] **M5-G** Every format round-trips through the app without changing a pixel or palette entry (automated tests per format).
  - Done: `tests/unit/test_m5_gate.gd`. Documents go out through the main screen's export (`MainScreen.export_indexed()`, what Export Picture runs once a file is picked) and back through its import (`import_from()`), screen in the tree; the imported document must hold exactly the exported frame and palette, with no warnings either way. 1260 round trips: every extension (png, gif, iff, ilbm, lbm, bmp, pcx) × palettes of 2, 3, 4, 5, 8, 15, 16, 17, 32, 64, 100, 128, 200, 255, 256 entries (every bit depth the writers pick) × 4 canvas sizes (odd widths, not multiples of 8 or 16) × random colours, colours with every low nibble 0 (an ILBM reader's 4-bit palette trap) and repeated entries; two layers flattened. Also: transparency in PNG, GIF and ILBM (all sizes but 256 for PNG/GIF, which M5-16 fills); exporting the imported document writes the same bytes; ILBM cycle ranges (forward, reverse, inactive, speeds 0.1 to 60) come back; animated GIF frames come back as layers, each equal to the compositor's frame. Made to fail on purpose: BMP writing 255 palette entries for 256 (caught), ILBM without the CMAP_OK flag (caught on the low-nibble palettes; this showed the test first missed it, as its brightest entry was white).

---

## M6 — Polish & release

### UI shell (can start earlier; finalised here)
- [x] **M6-01** Main window layout: top menu bar (File, Edit, Image, Layer, Palette, Select, View, Help); left toolbox (two icon columns) + options; centre canvas; right layers + cycle editor + 1× preview; bottom palette strip + playback; status bar.
  - Done: Help menu with About PixelForge… (version from the project settings, Godot version); M6-16 adds the shortcuts list. The 1× preview sits at the bottom of the right dock (View > 1× Preview hides it); the status bar runs under the playback bar. The left dock scrolls, as the toolbox, quick actions and options no longer fit at small window heights.
- [x] **M6-02** 1× preview window with aspect correction (always corrected).
  - Done: `ui/preview_panel.gd` (PreviewPanel) shows the shown document at one picture pixel to one screen pixel (UI scale undone), always with true pixel shape. Too big for the dock (or past 120 px high): shrinks by whole steps, labelled 1/N×. Follows the cycle clock.
- [x] **M6-03** Status bar: cursor x,y, index and RGB under cursor, zoom, selection size.
  - Done: `ui/status_bar.gd` (StatusBar): "x, y", "Index N" with a swatch and "r g b" (top visible layer, active palette; updates on paint and palette edits), "Selection W×H" (outline bounds), zoom. Empty off the picture. Fixed height (the taller of the colour swatch and a text line, so it no longer shrinks when the pointer leaves the picture), and margins inside its frame: 10 px at each side, clear of macOS's rounded window corners, and 2 px more under the text (2 rather than 3 keeps the window within 1280×720 at 2× with the plain font).
- [x] **M6-04** Icons for the tools and buttons added after the retro look (selection, custom brush, text, cycle editor, playback), in the M3-L2 style.
  - Done: new 12×10 icons for brush shapes (square, round, diamond, custom), fill regions (contiguous, global), cycle direction and mode, add range, overlap warning, centre axis, undo, redo and tile mode. `ToolOption.choice` takes icon ids; dropdown items are tinted by `AppTheme.tint_item_icons` (the highlighted item too). Undo, Redo and Tile Mode buttons under the toolbox ("QuickActions"), kept in step with the undo stack and the View menu. Tests: `tests/unit/test_ui_shell.gd`.

### Shortcuts & preferences
- [x] **M6-05** Action registry: every action has an id and a rebindable shortcut.
  - Done: `ui/actions.gd` (`Actions`, ported from TweenVision's and extended): id, name, group (its menu, or Tools / Palette / Playback / Canvas), default keys, current keys, a condition and whether holding the key repeats it (Undo, Redo). A key is a keycode with modifier masks; defaults use `KEY_MASK_CMD_OR_CTRL` (Cmd on macOS, Ctrl elsewhere). Every menu item registers its action as it is added (`MainScreen._menu_item()`), plus one per tool (default: the tool's own key), Swap Primary and Secondary (X), Colour Cycling On/Off (Tab) and Cancel (Esc): 80 actions. New default: Preferences on Cmd+,. `ui/shortcuts.gd` is gone. `MainScreen.handle_key()` runs the action for a key only when its menu item would not be greyed out (the menu's sync runs first), so Enter, Delete and the like keep their usual jobs when there is nothing to act on. Menus show the keys as accelerators (the menu bar's own shortcut handling is off, so keys go one way); tool and Undo/Redo/Tile tooltips follow changes. Tab is taken before it moves the focus, whatever action has it.
- [x] **M6-06** Shortcut editor with conflict detection; save to `user://`.
  - Done: Edit > Preferences > Shortcuts (`ui/shortcut_editor.gd`, `ShortcutEditor`): every action under its group with its keys. Set Key… (or a double click) waits for a key and makes it the only one; Add Key… adds one (up to 4). A key another action has is not taken unasked: the note names it ("⌘S is used by File > Save.") and Use Here moves it. Refused: Space (pans the canvas) and modifiers alone; Esc stops waiting without closing the window. Clear, Default, All Defaults. Changes work at once; Cancel puts every key back, OK writes `user://shortcuts.json`: only the keys that differ from the defaults, as portable text ("Cmd+Shift+S", Cmd meaning Ctrl off macOS), so the file works on every platform. Unknown actions and unreadable keys in it are left out; a key the file gives one action is taken from its default holder. Read only when the app runs, like the settings. Tests: `tests/unit/test_actions.gd`.
- [x] **M6-07** Preferences: UI scale 100–200%, theme (retro by default, D-06, or dark), optional pixel UI font, undo memory budget, autosave interval, grid colours.
  - Started early (asked for): `ui/app_settings.gd` (`AppSettings`, `user://settings.json`; a bad value gives the default for that value only; read only when the app runs, so tests keep the defaults) and Edit > Preferences… (`ui/dialogs/preferences_dialog.gd`): groups listed on the left (ItemList), the group's settings on the right under headings. Canvas: pixel grid colour; cell grid size (8×8, 4×8, 16×16 or custom width × height) and colour, moved here from the View menu, which keeps the Pixel Grid and Cell Grid switches (a note says when the cell grid is hidden). Input: trackpad / Magic Mouse scroll speed, 10–300 %. Changes show at once; OK saves, Cancel puts every setting back. Fits a 1280×720 window at 2× (tested).
  - Done: pages Interface, Canvas, Editing, Input, Shortcuts. Interface: theme (Retro, Dark), pixel font on/off, UI scale (Automatic, which follows the screen as before, or 100/125/150/175/200 %; a note says the pixel font is sharpest at whole scales). With the pixel font off the theme uses Godot's own font at 8 px (`AppTheme.named(name, pixel_font)`), the pixel font's size, so the main window and every page still fit 1280×720 at 2× (tested in both fonts; at 11 px the main window needed 386 of 360 px). Editing: undo memory per document, 16–4096 MB (default 256; `EditorSession.undo_budget`, kept for new documents), and the autosave interval, 0–60 minutes (default 2, 0 = off), stored for M6-09 to use.
- [x] **M6-08** Dark theme as the alternative to the retro theme, built from the same theme code.
  - Done: the Dark colours were already in `AppTheme` (retro.tres with its colours exchanged); now Preferences > Interface switches the whole window to it at once, dialogs, canvas surround and palette gaps included (they read the theme when they draw), and back on Cancel. Checked on screen in both themes and both fonts.

### Safety
- [x] **M6-09** Autosave to `user://autosave/` every 2 minutes.
  - Done: `ui/autosave.gd` (`Autosave`). Each run has an id (start time, process id, ticks) and keeps its working document as `autosave/<id>.pforge` (a normal document, written the safe way, via `.saving`) beside `<id>.json` (the document's own file or "" when untitled, title, time, process id). A Timer in MainScreen runs every Preferences > Editing interval (0 = off; only in the app, not in tests) and calls `autosave_now()`: it writes only when the document is unsaved and changed since the last autosave (undo-stack changes, first dirtying), and waits for the next time while a stroke is under way. Floating pixels and text being typed are not in the document yet, so they are not autosaved. The files go when the document is saved (or undo/redo reaches the saved state), replaced (New, Open, Import), or when the app quits normally. Cost: about 340 ms on the main thread for 32 layers of 1024 × 1024 (1.8 MB file), a few ms at usual sizes; a background writer can come later if needed.
- [x] **M6-10** Crash recovery on start (offer to restore autosaves).
  - Done: on start the app lists `Autosave.leftovers()`: autosaves whose process is no longer running (asked of the system, `kill -0` or `tasklist`: Godot's `OS.is_process_running()` only knows processes it started, so at first it took another open PixelForge for a crash; another PixelForge still open keeps its own; notes that cannot be read, or without their document, are removed), newest first. `ui/dialogs/recovery_dialog.gd` (`RecoveryDialog`): "Untitled, autosaved 2026-12-17 14:03" per line (tooltip: the original file), Restore, Delete, Later (keeps them for the next start). Restore opens the work as unsaved under its original file name (`EditorSession.recover()`: dirty, undo history cleared so undo never marks it saved), autosaves it at once as this run's and removes the old files.
- [x] **M6-11** Recent files list.
  - Done: File > Open Recent (`ui/recent_files.gd`, `RecentFiles`, `user://recent.json`): the last 10 documents opened or saved and pictures imported (a truecolour picture once its import dialog is done), newest first, "name — folder" with the full path as tooltip, and Clear Menu. Choosing one asks about unsaved changes first; a file that is gone is reported and leaves the list. Only the app writes the file (`RecentFiles.keep`).
- [x] **M6-12** Confirmation before closing unsaved documents (window close + New/Open).
  - Done: the app turns off auto-accept-quit; closing the window (and Cmd+Q) goes through `request_quit()`, the same question as New, Open, Import, Open Recent and Restore: "<name> has unsaved changes. Save them first?" with Save, Don't Save and Cancel. Save saves to the document's file, or asks for one with Save As first and carries on once it is saved (cancelling Save As cancels). Quitting removes this run's autosave. Tests for M6-09..12: `tests/unit/test_safety.gd`.

### Release
- [x] **M6-13** Export presets for Windows, Linux, macOS (Compatibility renderer).
  - Done: `export_presets.cfg`: PixelForge Windows (x86_64, one .exe with the pack inside), Linux (x86_64) and macOS (universal, .pforge declared as a document type). They export the files read at run time (`assets/palettes/*.hex`, `assets/godot_export/*.txt`, the font8x8 licence) and leave out addons (GdUnit4), tests, tools, resources, packaging. Versions follow `config/version` (tested). `tools/build_all.sh` exports all three and packs `build/release/PixelForge-<version>-windows.zip`, `-macos.zip` and `-linux-x86_64.tar.gz`, each with a README.txt from `packaging/` (Linux also: `install.sh`, desktop entry, MIME type for .pforge, 256 px icon). A .pforge given on the command line opens (`MainScreen.document_argument()`), as the desktop entry and the macOS document type hand files over.
  - Export templates are never downloaded on a developer machine: GitHub Actions does it. `.github/workflows/tests.yml` runs `tools/run_tests.sh` on Linux on every push to main and every pull request; `.github/workflows/build.yml` (Run workflow by hand, or a `v*` tag) installs Godot 4.8-stable and its templates, both checked against pinned SHA-512 sums from Godot's `SHA512-SUMS.txt`, runs `build_all.sh` and uploads the three archives; a tag must equal `v` + `config/version`, and makes a draft release with the archives. Both workflows ran on GitHub without errors (2026-12-17).
- [x] **M6-14** macOS signing/notarization plan; app icons per platform.
  - Decided 2026-12-17: no signing or notarization for now. macOS builds are ad-hoc signed by Godot's built-in signer (needed for Apple silicon to run them at all), not notarized; Windows builds are not signed. Each archive's README.txt tells the user how to allow it: macOS System Settings > Privacy & Security > Open Anyway (or `xattr -dr com.apple.quarantine`), Windows SmartScreen "More info" > "Run anyway". Later, with an Apple Developer ID: set codesign identity and notarization in the macOS preset, from GitHub secrets in the Build workflow.
  - Icon: our own 32 × 32 pixel-art anvil with sparks in a colour ramp (`tools/make_app_icon.py` writes `icon.svg`, the project and window icon; `assets/icons/app/pixelforge_1024.png`, which the Windows and macOS exporters turn into .ico and .icns; `packaging/linux/pixelforge.png`).
- [x] **M6-15** Performance check: 1024×1024, 32 layers, stroke latency and memory (~19 MB at 640×480×32).
  - Done: `tools/check_performance.gd` (in `tools/run_gpu_checks.sh`; needs a screen) runs the whole main screen with vsync off, 32 full layers each cycling 8 ranges, and fails when a stroke frame (95th percentile) is over 33 ms. Results on an Apple M1 (2026-12-17), 640×480 / 1024×1024:
    - Layer pixels 18.8 / 64.0 MB (RG8, as planned); process memory added 30 / 75 MB; texture memory 59 / 179 MB in all. The canvas and the 1× preview each upload their own texture per layer, so layer textures count twice (a shared texture per layer would save 19 / 64 MB of video memory and half the uploads, if ever needed).
    - Frames: idle 6.5 / 6.7 ms, cycling 9.8 / 9.1 ms (median).
    - Stroke latency (a stroke moving every frame): pencil 1 px 9.1 / 9.9 ms median, 10.2 / 11.1 ms at the 95th percentile; pencil 32 px 11.8 / 15.6 ms median, 14.7 / 18.2 ms at the 95th percentile (one 39 ms first frame at 640×480). End of stroke (undo step) 1-6 ms; undo and redo shown in about 10 ms.
    - Undo steps are compressed: a whole-layer fill of one colour holds almost nothing, a stroke about 0.1 MB.
    - Found and fixed: a whole-layer fill took 0.3 s at 1024×1024 (0.09 s at 640×480), all of it in FloodFill checking every pixel in GDScript. `core/raster/flood_fill.gd` now matches rows made only of the start pixel with one native comparison, keeps one mask per row so native `find`/`rfind` stop at the row's end, and marks a stretch taken at its first pixel only. Whole-layer fill now 7 ms (19 ms until shown). Worst cases at 1024×1024: noise, global 205 → 158 ms; a comb of 524,000 one-pixel runs 559 → 615 ms. `tests/unit/test_flood_fill.gd` checks regions against a pixel-by-pixel search on random pictures.
- [x] **M6-16** User documentation / Help menu (shortcuts list, about).
  - Done: `docs/MANUAL.md`, the user manual (first picture, screen, tools, palettes, cycling, blending, layers, selections and brushes, text, view, files, preferences, safety, shortcuts, troubleshooting). It reads as plain Markdown and goes beside the app in every release archive (`tools/build_all.sh`) and into the exported app (`export_presets.cfg` include filter). Help > PixelForge Manual (F1): `ui/dialogs/manual_window.gd` (ManualWindow) lists the sections on the left and shows one at a time; `ui/manual_text.gd` (ManualText) turns the manual's Markdown subset into BBCode (headings, paragraphs, lists, tables, bold, italics, code, links to sections); "Ctrl+" reads "Cmd+" on macOS. Help > Keyboard Shortcuts…: `ui/dialogs/shortcuts_window.gd` (ShortcutsWindow) lists every command with a key, as the keys are now; Change Shortcuts… opens Preferences at the Shortcuts page. The theme styles RichTextLabel (ink on the background colour in the list box, links in the accent colour without underline, which the pixel font draws as crossed out). Tests: `tests/unit/test_help.gd` (every default key matches the manual's Shortcuts table and Tools table, every link has a section, every character is in the pixel font, the windows fit 640×360), `test_release.gd`.
- [x] **M6-17** Licences dialog (port from TweenVision): PixelForge licence, Godot and its third-party licences, font8x8 public-domain notice, GdUnit4 is dev-only and not shipped.
  - Done: PixelForge is MIT (`LICENSE`, 2026, same as TweenVision). Help > Licences… and a Licences… button in About open `ui/dialogs/licenses_dialog.gd` (LicensesDialog): PixelForge (version and licence), Godot Engine, Pixel font (font8x8, public domain, with its notice), Built-in palettes (the source table of `assets/palettes/README.md`), Parts of Godot (every third-party component, its copyright holders and licence), then one entry per licence text. Hard-wrapped licence paragraphs are joined so they wrap to the window. It shares `ui/dialogs/section_window.gd` (SectionWindow: sections on the left, BBCode page on the right, made when first shown) with the manual window; subclasses call `super()` first in `_init`, as Godot runs the base `_init` after theirs otherwise. `LICENSE` and the palette README are exported with the app and `LICENSE` goes into every release archive; GdUnit4 stays out (`addons/*` excluded, tested). Tests: `tests/unit/test_licenses.gd`, `test_release.gd`.

---

## M7 — Retro targets (after v1)

### Framework
- [x] **M7-01** Target profile plug-in module interface: resolution, locked palette, per-cell rules, native exporters.
  - Must also cover the Amiga (M7-15..21), which has no attribute cells: a profile can have several modes (and PAL/NTSC sizes) to choose from, limit the number of palette entries (2^bitplanes), fix the colour depth (Palette bit depth), derive palette entries from others (Extra Half-Brite), set the pixel aspect, and give rules per pixel that depend on the pixel to the left (HAM6) instead of per cell. Clash overlay, strict mode and auto-fix work on "places that break the rule", whether cells or pixels.
  - Done: `core/targets/` (uses model, raster and io; the model does not use it).
    - `TargetProfile` (a machine: modes, native exporters, make_document()); each machine is a module folder under `core/targets/` with a class extending it, listed in `TargetProfiles.built_in()` (the ZX Spectrum since M7-06); `TargetProfiles.register()` adds others while running (tests use it). `TargetProfiles.choice_of(document)` looks up a document's profile, mode and screen.
    - `TargetMode`: screens (`TargetScreen`: size and pixel aspect, e.g. PAL and NTSC), `colors` (entries allowed), `bit_depth`, `fixed_palette` (kept locked), `rules`, and derive() for entries made from others (work at the mode's bit depth: Extra Half-Brite halves the 4-bit value). fitted_palette() and palette_problems() fit or check a palette.
    - `TargetRule` checks "places" (places() grows an area to whole places; check() returns `TargetClash`es: a rect and a message) on the picture as exported: visible pixel layers stacked as stored, clear pixels showing the background index (`TargetCheck.picture_of()`, native flatten). Rules included: `CellColorsRule` (N colours per W×H cell, optional free background; override cell_problem() for machine details such as BRIGHT) and `IndexLimitRule` (only the first N entries; clashes are runs in a row). A HAM rule overrides places() to run to the row's end.
    - `TargetExporter`: id, name, extension, modes; problems() and write() on an IndexedPicture.
    - `TargetCheck`: clashes(document, mode, area) for M7-02..04; problems(document) for the user (unknown target, canvas size, palettes).
    - Document keeps `target_profile`, `target_mode`, `target_screen` ids (set_target(), has_target()). **.pforge format 4** adds `"target"`; MigrationChain step (format 3 = none) and `tests/data/v3_one_layer.pforge`. A target PixelForge does not know is kept and saved again unchanged, with a warning on open; problems with a known target are open warnings too.
    - EditorSession: new_target_document(), set_target() (undoable `TargetCommand`; the canvas must already have the screen's size), clear_target(), target_choice().
    - New dialog: a Target choice (None, then each machine's modes and screens) shown only when there are profiles; a target sets the size and palette. Setting the target of an open document: Image > Target (M7-06).
    - Tests: `tests/unit/test_targets.gd` with `tests/support/test_target.gd`, a made-up machine with a cell mode (fixed palette), a bitplane mode (PAL/NTSC, 4-bit, half-brite entries) and a multicolour mode (free background).
- [x] **M7-02** Clash overlay: outline offending cells in red while drawing.
  - Done: `editor/clash_tracker.gd` (ClashTracker, owned by EditorSession as `clashes`) keeps each rule's clashes for the document's target. Pixel changes on shown layers are gathered and checked at most once per frame, and only around the change: each rule checks the places around the changed area again, and a clash reaching into them is checked again whole (so runs split and join correctly). Layers, visibility or kind, the background index, the target and the canvas size check everything again. `core/view/clash_overlay.gd` (ClashOverlay, on the canvas above the grid) outlines the places in red and white dashes, 2 screen pixels wide, inside each place, so they show on any colour. View > Clash Overlay (on by default; greyed out without a known target). The status bar says what is wrong under the pointer ("Cell: 3 colours, 2 allowed.", tooltip in full), elsewhere how many clashes there are. Rule messages are kept short to fit there. In the manual since M7-06. Tests: `tests/unit/test_clashes.gd` (incremental checks equal a full check over 300 random edits in a cell mode and a bitplane mode).
- [x] **M7-03** Strict mode: tools refuse writes that break the current cell.
  - Done: Image > Strict Mode (off by default, kept for the session across documents, not saved; greyed out without a known target). `editor/strict_guard.gd` (StrictGuard, made by `EditorSession.strict_guard(layer)`) is asked by PixelStroke before each pixel, so every painting tool, the fill, Fill Selection, Delete and text follow it (strokes go pixel by pixel while it is on). A write is refused only when it would break a place that is right now: places already broken can be painted, so they can be mended. It judges the exported picture: pixels under an opaque pixel of a shown layer above, and hidden or Reference layers, are free; erasing counts what shows through (lower layers or the background). Refused pixels are skipped and the rest of the stroke goes on, so a fill paints up to the cells it would break. Note: a write that paints over a cell's only pixel of a colour swaps colours and is allowed, and can let the rest of the cell follow. The status bar shows "Strict: <reason>" for 2 s (`strict_refused` signal, once per stroke per reason).
  - Rules: `TargetRule.refusal()` (default checks the pixel's place before and after on a copy) and `TargetRule.judge()` returning a per-stroke `RuleJudge`; `CellColorsRule` hands out a judge that keeps each cell's colour counts up to date (still asks `cell_problem()`, so machines overriding it are judged their way). A full-screen 320×200 fill in strict mode: 2.8 s with per-pixel checks, 0.29 s with the judge (M1). Tests: `tests/unit/test_strict.gd` (judge equals per-write checks over 2000 random writes).
- [x] **M7-04** Auto-fix: best colours per cell by pixel count, remap rest to nearest allowed.
  - Done: Image > Fix Clashes (greyed out with no clashes) runs `EditorSession.fix_clashes()`: fixes the places breaking the target around the selection (whole places it touches) or everywhere, as one undo step "Fix Clashes". The fix works on the picture as exported (`TargetCheck.fixed_picture()`: the rules in turn, going round again while they change anything, 4 times at most), then each changed pixel is written to the shown layer whose opaque pixel shows it; pixels showing the background are painted on the active layer (or the lowest shown layer that can be painted). Hidden and Reference layers are not touched. Pixels on locked or text layers are left, and the user is told how many clashes could not be fixed.
  - Rules: `TargetRule.fix(picture, colors, background, area)` (default: cannot fix) and `TargetRule.nearest_allowed()` (nearest in OKLab). `CellColorsRule.fix()`: each broken cell keeps its most used colours (`kept_colors()`; ties keep the lower index; a free background is kept on top), the rest take the nearest kept colour; machines overriding cell_problem() (Spectrum BRIGHT) may need to override fix() too. `IndexLimitRule.fix()`: entries past the limit take the nearest of the first N, clear pixels showing such a background included. A 320×200 picture of noise (every cell broken): 121 ms (M1). Tests: `tests/unit/test_autofix.gd`.
- [x] **M7-05** Attribute view framework.
  - Done: `core/targets/attribute_view.gd` (AttributeView: id, name, cell size (1×1 for views per pixel); fields() of `AttributeField` (id, name, kind COLOR, FLAG or NUMBER, maximum); values(), describe(), render() of whole cells into an RGBA8 picture, set_value() and can_edit()), working on the picture as exported. Modes list theirs in `TargetMode.attribute_views` (the first is the usual one). Generic `core/targets/views/cell_colors_view.gd` (CellColorsView, `CellColorsView.of(rule)` for any CellColorsRule): fields Colour 1..N (most used first, a free background left out), drawn as one band per colour from the top, editing a field recolours that colour's pixels in the cell. M7-08 (Spectrum), M7-13 (C64) and M7-19 (Amiga planes) add views of their own.
  - Editor: `editor/attribute_renderer.gd` (AttributeRenderer, EditorSession `attributes`): the chosen view (none by default; kept by id while the target has it), its picture redrawn around changed pixels once per frame and whole when layers, palette, background, size or target change. `EditorSession.set_attribute(pixel, field, value)` edits through the view in one undo step ("Change Colour 1"), writing to the layers that show the pixels (shared with Fix Clashes; locked or text layers are left and the user told).
  - UI: `core/view/attribute_layer.gd` (AttributeLayer) draws the picture over the canvas pixels, under the grid and clash outlines. View > Attribute View (toggle, a shortcut can be given; the view chosen last, else the first) and View > Choose Attribute View (greyed out unless the mode has several). The status bar shows the cell's values under the pointer ("Colours 1, 0") when no clash is there. Editing from the screen (fields per cell) comes with the machines' views (M7-08). Tests: `tests/unit/test_attributes.gd`; TestTarget gained the cell colours view and a per-pixel "Index" view.

### ZX Spectrum (first)
- [x] **M7-06** Profile: 256×192, 8×8 cells, 1 ink + 1 paper, shared BRIGHT bit.
  - Done: `core/targets/zx_spectrum/` (the first machine module, listed in `TargetProfiles.built_in()`). `ZxSpectrumProfile` (id `zx_spectrum`): mode "Screen", 256×192, pixel aspect 1.0 (as the canvas preset), 16 entries at 8 bits, the built-in "ZX Spectrum" palette as its fixed (locked) palette (0-7 normal at 0xD7, 8-15 bright, bits G R B). `SpectrumCellRule` (a CellColorsRule, 8×8, 2 colours) overrides cell_problem(): black (0 and 8) counts as one colour and goes with either half; otherwise all normal or all bright ("Cell: bright and normal mixed."). Its fix() takes the half most coloured pixels show, moves the others to their colour in that half (black stays), keeps the 2 most used colours and moves the rest to the nearest. Strict mode's cell judge works with it unchanged. Attribute view: the generic Cell Colours view until M7-08. No exporters yet (.scr is M7-09).
  - Image > Target (deferred from M7-01): None and every machine screen. A document that already suits the target (size, palette, no clashes) just takes it; otherwise `ui/dialogs/convert_target_dialog.gd` (ConvertTargetDialog) offers **Convert** (fit: scale to fit, stretch or crop/pad centred, when the size differs; layers: flatten into one or keep, when there are several), **Set Target Only** (same size only; leaves the pixels and says what does not suit) or Cancel.
  - Conversion goes through full colour (`core/targets/target_convert.gd`, TargetConvert: shown_rgb() of the picture as exported, fitted() to the screen, nearest_picture(), nearest_table()), then `TargetMode.convert(rgb, palette, background)`: nearest colours, each rule's `convert()` (CellColorsRule: per cell, the combination of `max_colors` entries, plus a free background, with the smallest total OKLab difference over the cell's RGB pixels, tried exhaustively within each of `candidate_sets()` up to 600 combinations, else greedily; SpectrumCellRule's sets are its two halves), then fix rounds. `EditorSession.convert_to_target()` makes it one undo step (CanvasCommand + LayersCommand when flattening + PaletteCommand with the mode's palette and new colour indices + TargetCommand): flattening makes one "Converted" layer and keeps Reference layers; keeping writes each converted pixel to the layer showing it, other pixels the nearest colour. A 320×200 VGA picture to the Spectrum: 96 ms (M1). Tests: `tests/unit/test_convert_target.gd`.
  - Dithering (the convert dialog's "Dithering": None, Ordered (Bayer 4×4), Floyd-Steinberg, as ColorMapper names them; kept between conversions). `TargetMode.convert(..., dithering)` maps through ColorMapper first; CellColorsRule.convert() then chooses each cell's entries for the colours their mixes make (a colour costs its OKLab distance to the nearest mix of two entries, plus MIX_NOISE 0.25 × share × (1 − share) × the pair's squared distance, so near pairs beat far ones) and places pixels with Knoll's pattern over the cell's entries (ORDERED, ColorMapper per entry set) or Floyd-Steinberg over the whole picture with each pixel limited to its cell's entries. A colour the palette has stays undithered. 320×200 VGA picture to the Spectrum: none 106 ms, ordered 158 ms, Floyd-Steinberg 235 ms, no clashes (M1).
  - Also: Image > Scale Image… (`ui/dialogs/scale_image_dialog.gd`: px or %, keep proportions; nearest pixel, every layer, one undo step) beside Resize Canvas, whose size fields are now wide with "px" beside them (the numbers were cut off). The New dialog's targets now name the machine ("ZX Spectrum, Screen — 256×192"), as the closed button shows only the item. Manual: new "Retro targets" section (targets, clash overlay, strict mode, fix clashes, attribute view). Tests: `tests/unit/test_zx_spectrum.gd` (the fix mends 64 random cells; the strict judge agrees with per-write checks over 1500 random writes).
- [x] **M7-07** FLASH attribute: swap ink/paper every 16 frames, driven by `CycleClock`.
    - Per-cell flags in the model (since M7-08 in `TargetCells`, bit `FLAG_FLASH`). Kept by `CanvasCommand` states; `TargetCellsCommand` changes them alone.
    - `TargetMode.flash` and `flash_seconds` (cells: `attribute_cell`); the Spectrum: 8×8, 16 frames / 50 Hz = 0.32 s.
    - EditorSession: flash_cell(), is_flashing(), set_flash(area, on), toggle_flash() (selection; off when every touched cell flashes). Flips and rotations turn the flag grid with the pixels (when the size is a whole number of cells); other size changes clear it.
    - `FlashRenderer` (session `flash`): an RGBA picture of the flashing cells as the mode's first attribute view draws their other half (`AttributeView.render_flash()`), redrawn where pixels or kept cells change. CanvasArea's `FlashLayer` (above the pixels) shows it on odd halves of `CycleClock.time` while cycling is enabled.
    - Image > Toggle Flash (`toggle_flash`), enabled with a FLASH target and a selection.
    - .pforge format 5: "target" gains "flag_width", "flag_height" and "flags" (hex; renamed in format 6). Damaged flags are left out with a warning. Fixture `tests/data/v4_spectrum.pforge`.
    - Tests: `tests/unit/test_flash.gd`.
    - Not yet: GIF export and the 1× preview do not flash. (One-colour cells flash to their kept ink since M7-08.)
- [x] **M7-08** Attribute view/editor (ink/paper/bright/flash).
    - Decisions (user): each cell's ink and paper are **stored** beside the pixels, as the machine does; editing is an **Attribute tool** that paints cells.
    - Model: `core/model/target_cells.gd` (TargetCells: per attribute cell one byte of flags and `per_cell` kept colours, 255 = none; make(), of() (validated), cell_at(), cells_in(), flags_at(), colors_at(), set_flags(), set_colors(), changed_area(), turned() for flips and rotations). `Document.target_cells` (a copy; null when nothing is kept) and set_target_cells() replace M7-07's flag fields. `TargetMode.attribute_cell`, `kept_colors` (the Spectrum: 8×8, 2) and `flash`. `TargetCheck.cells_of(document, mode)` gives the cells a mode works on (the document's when they are its cells; flags of format 5 files kept).
    - Views: `core/targets/attribute_picture.gd` (AttributePicture: the picture as exported, background, palette colours and the cells, changed in place) is what views now read and change: values(), describe(), render(), set_value(), plus `paint(shown, pixel, wanted)` (several fields at once, -1 leaves one) and `render_flash()`. CellColorsView moved over (its render_flash() swaps the two most used colours).
    - `core/targets/zx_spectrum/spectrum_attribute_view.gd` (SpectrumAttributeView, "Ink & Paper", the Spectrum's first view): fields Ink, Paper (entries in the cell's half), Bright, Flash. The pixels decide the colours shown; kept colours decide which is ink and give a missing one; without any, the paper is the colour most pixels show. BRIGHT comes from the pixels, then the kept colours. Painting maps ink pixels to the new ink and every other pixel to the new paper (mends broken cells); a colour asked for brings its half unless Bright is asked for. Drawn as paper with a centred ink square (checkerboard when flashing).
    - Editor: `editor/shown_writer.gd` (ShownWriter: writes exported-picture changes back to the layers showing them, many times per stroke; shared with Fix Clashes and set_attribute()). EditorSession: target_cells(), paint_view(), begin_attributes() / paint_attributes() / end_attributes() / cancel_attributes() (each cell once per stroke, live; one undo step "Paint Attributes": PixelCommands + `TargetCellsCommand`), attributes_at(), describe_attributes(); set_attribute() keeps cells too. Locked or text layers: reported through problem_found.
    - `editor/tools/attribute_tool.gd` (AttributeTool, key A, icon "attribute"): Ink (primary; the right button swaps) and Paper toggles, Bright and Flash Keep/Off/On; Alt-click picks ink and paper; greyed out without a target that has attributes. The status bar shows the cell's values while it is chosen.
    - .pforge format 6: "target" keeps "cell_width", "cell_height", "flags" and "colors" (hex). Fixture `tests/data/v5_flash.pforge`.
    - Tests: `tests/unit/test_attribute_editor.gd`; test_flash and test_attributes moved to the new API.
    - Not yet: conversion (Image > Target) does not store the ink and paper it chose; cells get them from the pixels (paper = most used).
- [x] **M7-09** `.scr` import/export (6,912 bytes: 6,144 bitmap + 768 attributes) + round-trip test.
    - `core/targets/zx_spectrum/scr_format.gd` (ScrFormat, the Spectrum profile's exporter): bitmap rows in the machine's order (`bitmap_address(y, column)`: thirds, then character-row line, then character row), bit 7 leftmost, 1 = ink; attributes FLASH, BRIGHT, paper, ink. Writing takes each cell's ink and paper from SpectrumAttributeView.attribute_of() (a cell with no ink: black, or white on black paper); reading sets the pixels and keeps every cell's ink, paper and FLASH (TargetCells), so a file comes back byte for byte (except the bitmap of cells whose ink and paper are the same colour). Refuses a picture that is not 256×192 or breaks the limits ("N cells break the Spectrum's limits: Image > Fix Clashes mends them.").
    - `TargetExporter` now writes an `AttributePicture` (the picture as exported with the kept cells) instead of an IndexedPicture, gives its file filter(), and can read: can_read(), recognizes(bytes, extension), read(bytes) → `core/targets/target_import.gd` (TargetImport: mode, screen, pixels, cells, or an error; make_document(profile, title)).
    - Import: `PictureImport.read()` tries every profile's readable formats first (by extension, so it stays in core/targets: io may not use targets); `PictureImport.import_filters()` adds their extensions to the import dialog. The document gets the mode's size, locked palette, target and cells, one layer named after the file, and is clean.
    - Export: File > Export for Target… (`export_target`, greyed out unless the target has a format; the File menu now syncs like the others): `EditorSession.target_formats()` and `export_target(path)` (format by extension, else the first).
    - Tests: `tests/unit/test_scr.gd` (row order, a hand-made screen, byte-for-byte round trips of random screens, a drawn picture out and back, refusals, the menu and filters).

### C64
- [x] **M7-10** Hires bitmap profile: 320×200, 8×8 cell 2 of 16 colours; Art Studio export (bitmap + screen RAM).
    - `core/targets/c64/` (listed in `TargetProfiles.built_in()` after the Spectrum): `C64Profile` (id `c64`, "C64"): mode "Hires Bitmap" (`hires`), screen 320×200 at pixel aspect 0.94 (as the C64 hires preset, PAL), 16 entries at 8 bits, fixed palette "C64 (Pepto)". New `TargetMode.other_palettes`: other measurements a document may keep instead ("C64 (Colodore)"): palette_problems() accepts them and fitted_palette() keeps the one the document has. Rule: CellColorsRule 8×8, 2 colours ("Foreground and background"). Attribute cells 8×8 keeping 2 colours (no FLASH).
    - Views: the two-colour cell logic of M7-08 moved into a generic `core/targets/views/cell_pair_view.gd` (CellPairView: first/second colour names, look() for colours that count as one, pair_of() / resolve() of kept and shown colours, paint() / repaint(), render() as background with a centred foreground square (checkerboard when flashing), render_flash()). `SpectrumAttributeView` now extends it (adds BRIGHT, FLASH and the halves). The C64's first view is a CellPairView "Screen RAM" (Foreground, Background), then Cell Colours; the Attribute tool paints foreground = primary, background = secondary. (M7-13 adds the multicolour colour-RAM view.)
    - `core/targets/c64/art_studio_format.gd` (ArtStudioFormat, extension .art; also reads .aas and .hpi): load address $2000, 8,000-byte bitmap cell by cell (8 bytes per 8×8 cell, bit 7 leftmost, 1 = foreground), 1,000 bytes of screen RAM (foreground << 4 | background), then the border colour (the document's background) and zero padding to 9,009 bytes. Reading accepts any file of at least 9,002 bytes loading at $2000 (sources disagree on what follows the screen RAM: ShowVIC's format list gives 9,009 bytes; others 9,002) and keeps each cell's colours, so the bitmap and screen RAM come back byte for byte. Refuses pictures that break the limits.
    - A 320×200 VGA picture to C64 hires with ordered dithering: 305 ms, no clashes; Art Studio export 77 ms (M1).
    - Tests: `tests/unit/test_c64.gd`; test_targets now unregisters every built-in profile for its New dialog test.
    - M7-14: shown by VICE exactly as PixelForge shows it. Still to check against Art Studio itself: the 7 bytes after the screen RAM (border, padding).
- [x] **M7-11** Multicolour bitmap profile: 160×200 double-wide, 4×8 cell 3 free + 1 global background; Koala export (10,003 bytes).
    - Mode: `C64Profile` gains `&"multicolor"` "Multicolour Bitmap", 160×200 at pixel aspect 1.87, the same Pepto / Colodore palettes; rule CellColorsRule(4×8, 3, free background) "Three colours and the background"; attribute_cell 4×8, kept_colors 3. The shared background ($D021) is the document's background_index; new Palette > Use Primary as Background (`EditorSession.set_background()`, one undo step) sets it.
    - View: generic `core/targets/views/cell_slots_view.gd` (CellSlotsView: N named slots beside a free background; slots_of() places shown colours, kept colours keep their slot; slot_for(); paint() recolours slot by slot; render() as bands, background first). The C64 multicolour view is "Screen & Colour RAM" (Screen hi, Screen lo, Colour RAM), then Cell Colours; the Attribute tool paints Screen hi = primary, Screen lo = secondary. This covers most of M7-13.
    - Format: `core/targets/c64/koala_format.gd` (KoalaFormat, .koa; reads .kla too): load address $6000, bitmap 8000 cell-ordered (2 bits a pixel: 00 background, 01 screen hi nibble, 10 screen lo, 11 colour RAM), screen RAM 1000, colour RAM 1000, background byte; 10,003 bytes. Import keeps every cell's slots and the background (`TargetImport.background`).
    - Tests: `tests/unit/test_c64_multicolor.gd` (13): mode, clashes, slots, paint / render, Attribute tool, conversion, byte layout, reading, byte-for-byte round trips, refusals, menus, background item.
    - Measured: the 160×200 sunset converted (ordered dither) in 1175 ms with no clashes; Koala export 37 ms.
    - M7-14: shown by VICE exactly as PixelForge shows it. Still to check: loading the export in Koala Painter itself.
- [x] **M7-12** Sprite profile: 24×21 hires / 12×21 multicolour; 64-byte sprite blocks.
    - Modes: `C64Profile` gains "Hires Sprites" (`sprite_hires`, 24×21, aspect 0.94) and "Multicolour Sprites" (`sprite_multicolor`, 12×21, aspect 1.87), each with sheets of 1, 8, 32 and 64 sprites, 8 to a row (screens `sprites_N`; `C64Profile.sheet_size()`). The background colour is transparent. Hires: CellColorsRule(24×21, 1, free background). Multicolour: new generic `core/targets/rules/shared_colors_rule.gd` (SharedColorsRule: per cell `own_colors` beside `shared_colors` entries common to the whole picture; the shared entries are not stored but are the ones leaving the fewest cells broken (best_shared(), ties: kept colours, then more cells, then more pixels); places are the whole picture; fix() keeps the shared colours and each cell's most used own colours; its strict-mode judge keeps per-cell counts and refuses writes that leave more cells broken). Kept per sprite: the sprite colour, then multicolour 1 and 2.
    - View: `CellSlotsView` gains shared slots (`shared_slots`, shared_of(): the same colours in every cell, kept ones first and in place; not paintable). "Sprite Colours" (Sprite colour, Multicolour 1, Multicolour 2) for multicolour, "Sprite Colour" for hires; then Cell Colours. The Attribute tool paints the sprite colour.
    - Formats: `core/targets/c64/sprite_pad_format.gd` (SpritePadFormat, .spd; reads .spr too): writes SpritePad 1.8 (background, multicolour 1, multicolour 2, then 64-byte sprites: 21 rows of 3 bytes, then colour in bits 0-3 and bit 7 for multicolour; pairs 01 = multicolour 1, 10 = sprite colour, 11 = multicolour 2); trailing transparent sprites left out. Reads 1.8 and "SPD" V1-V5 (sprites and colours only; layouts as laamella-gad/batchpad documents them; V1's count byte taken as count or count − 1, whichever fits the file). The smallest sheet that holds the sprites; more than 64 are cut with a warning; mixed hires and multicolour files read as multicolour with a warning. Not kept: attribute bits 4-6 (overlay, expansion) and a hires file's multicolours. `sprite_blocks_format.gd` (SpriteBlocksFormat, .bin, write only): the 64-byte blocks alone.
    - Tests: `tests/unit/test_c64_sprites.gd` (13): modes and sheets, limits, shared colours, fix, the strict judge against full checks over 400 random writes, the view and Attribute tool, conversion, reading 1.8 / V1 / V5 / hires, byte-for-byte round trips (1-64 sprites, both kinds), a drawn sheet out and back, refusals, menus.
    - Measured: a 320×200 picture to a 32-sprite multicolour sheet (ordered dither) 92 ms, no clashes; SpritePad export 12 ms (2,051 bytes).
    - M7-14: the blocks shown by VICE exactly as PixelForge shows them (colours and multicolour flags read by the C64). Still to check: opening the exports in SpritePad.
- [x] **M7-13** Screen RAM / colour RAM attribute view.
    - Already there: M7-10's Screen RAM (hires), M7-11's Screen & Colour RAM (multicolour), M7-12's Sprite Colours.
    - `CellSlotsView.part()`: a view of some of the slots (`presented`; fields and bands of those slots only, slots still worked out over all of them). Multicolour now lists Screen & Colour RAM, **Screen RAM** (Screen hi, Screen lo) and **Colour RAM**, then Cell Colours; the formats still write through the whole view.
    - Moving colours: painting a slot a colour another slot of the cell holds moves it there with its pixels as they are, and the slots swap (`paint_slots()`: pixels whose colour the cell keeps stay; the others take their slot's new colour, or the first new colour no pixels show). Shared sprite slots are never swapped. Plans the colour RAM without redrawing; Koala writes each colour where it was put.
    - `EditorSession.paint_view()` prefers the view shown when it can paint, so the Attribute tool paints the colour RAM with the primary colour in the Colour RAM view.
    - Tests: `tests/unit/test_c64_ram_views.gd` (6).
- [x] **M7-14** Emulator round-trip verification procedure (documented).
    - `docs/EMULATOR_CHECKS.md`: why, running the checks, the automated C64 and ZX Spectrum checks, the original programs by hand, FLASH timing by eye, the steps for a new machine (M7-21, M7-26), and a results table.
    - `tools/check_c64_vice.gd` (run by `tools/run_emulator_checks.sh` with `GODOT_BIN` and `VICE_BIN`): six cases (Koala scene and pattern, Art Studio scene and pattern, multicolour and hires sprites) exported with PixelForge's formats, each wrapped in a viewer PRG, run in VICE's x64sc (fresh config, warp, no CRT filter, pepto-pal, `-limitcycles`, `-exitscreenshot`), and the display window compared pixel for pixel (nearest of the 16 colours), plus the border; reports VICE's colours that differ from PixelForge's palette; keeps files, PRGs, screenshots and a red difference picture.
    - `tools/c64_viewer.gd` (C64Viewer): PRGs with "10 SYS 2061" and hand-assembled 6502 (Asm) for Koala (bank 1, bitmap $6000, screen RAM to $4400, colour RAM to $D800), Art Studio (bank 0, bitmap $2000, screen RAM to $0400, border) and SpritePad 1.8 (file at $1FFD, sprites at $2000, colours and multicolour flags read by the C64). Tests: `tests/unit/test_c64_viewer.gd` (4).
    - Result (2026-12-17, VICE 3.7.1 arm64 GTK3 on macOS): all 6 cases match pixel for pixel, borders right, all 16 colours identical to "C64 (Pepto)". Negative control: damaged files fail in exactly the damaged cell or row. About 45 s for the six cases.
    - ZX Spectrum: `tools/check_zx_zesarux.gd` (ZESARUX_BIN): a converted scene and a pattern (own ink and paper per cell, BRIGHT bands, both blacks, FLASH every 7th cell) exported as .scr; ZEsarUX runs as a 48K with no window, recording raw video (BGR, 352×304), and over ZRCP loads the file at 16384 and exits; the last frame is compared (flashing cells in either phase). Both match; ZEsarUX's normal colours are C0 where PixelForge's palette has D7 (reported, not a failure). Damaged files fail by exactly the damaged pixels. (`save-screen` gives an all-black BMP in ZEsarUX 12.1, so the video is used.)
    - Shared: `tools/screen_compare.gd` (ScreenCompare: nearest-colour matching that treats same-coloured entries as one, an alternative per pixel, the expected window searched only when mostly wrong, a red difference picture, a palette report). `tools/run_emulator_checks.sh` runs each check whose emulator is given (VICE_BIN, ZESARUX_BIN). Tests: `tests/unit/test_screen_compare.gd`.
    - Still open (needs the original programs, see the document): Art Studio's last 7 bytes (9,009 vs 9,002), Koala Painter and SpritePad loading the exports, and FLASH timing by eye.

### Amiga (third)
Amiga screens have no attribute cells: the limits are the number of bitplanes (so the number of colours), 12-bit colour (4 bits per channel, 4,096 colours) and, in HAM, a rule per pixel. Colour cycling is native (Deluxe Paint), and ILBM export with `CRNG` already exists (M5).

| Mode | PAL | NTSC | Colours (planes) | Pixel aspect (PAL / NTSC) |
| --- | --- | --- | --- | --- |
| LowRes | 320×256 | 320×200 | 32 (5) | 1.07 / 0.83 |
| LowRes Interlaced | 320×512 | 320×400 | 32 (5) | 2.14 / 1.67 |
| HiRes | 640×256 | 640×200 | 16 (4) | 0.54 / 0.42 |
| HiRes Interlaced | 640×512 | 640×400 | 16 (4) | 1.07 / 0.83 |
| Super-HiRes (ECS) | 1280×256 | 1280×200 | 4 (2) | 0.27 / 0.21 |
| Super-HiRes Interlaced (ECS) | 1280×512 | 1280×400 | 4 (2) | 0.54 / 0.42 |

Aspects follow the existing presets (PAL lowres 1.07, NTSC lowres 0.83): hires halves them, interlace doubles them.

- [x] **M7-15** OCS profile: LowRes, LowRes Interlaced, HiRes, HiRes Interlaced, each with PAL and NTSC sizes (table above); colours limited to 2^planes entries at 4 bits per channel. The New dialog offers every mode (the presets today have only PAL lowres and hires interlaced). Optional overscan sizes (e.g. 352×272 / 704×544 PAL); check them before adding.
    - `core/targets/amiga/amiga_profile.gd` (AmigaProfile, id `amiga_ocs`, "Amiga OCS", platform "Amiga", listed after the C64; ECS will be a profile of its own, `amiga_ecs`): modes `lowres`, `lowres_laced` (5 planes, 32 colours), `hires`, `hires_laced` (4 planes, 16), each with screens `pal` and `ntsc` (sizes and aspects as the table; LowRes Interlaced NTSC is 1.66, 0.83 × 2 rounded). Free palette at 4 bits; rule IndexLimitRule(2^planes, "N colours (P bitplanes)"). No attribute views (M7-19) or exporters (M7-18) yet: Export Picture's ILBM still works.
    - `TargetMode.start_palette`: the palette a free mode's new documents start with (fitted); the Amiga's is DawnBringer 32 (LowRes) or 16 (HiRes), every colour distinct at 4 bits. VGA (M7-22) can use it for "VGA mode 13h default".
    - `TargetMode.palette_for(rgb, palette)`: the palette Image > Target's conversion uses. Fixed palettes as before; a free palette is kept (fitted to the bit depth) when it has no more entries than the mode shows, else the mode's `colors` are chosen for the picture by the Quantizer (before, the first `colors` entries were kept, which for a 256-colour picture meant mostly unused ones).
    - Platforms (user decision): `TargetProfile.platform` (the machine family; defaults to the name) and `describe_mode()`; a platform with several profiles prefixes their ids with its own (`amiga_ocs`, `amiga_ecs`) and their names ("Amiga OCS"). `TargetProfiles.platforms()` and `of_platform()`. The Spectrum and C64 ids (`zx_spectrum`, `c64`) already start with their platform and stay, as saved documents use them.
    - Image > Target: None, then a submenu per platform (ZX Spectrum, C64, Amiga; the platform of the document's target marked "•"), items being the mode and screen ("HiRes Interlaced (PAL) — 640×512"); a platform with several profiles shows each under a heading of its name. `MainScreen.target_submenu(platform)`. The New dialog (an OptionButton, so no submenus) has a heading per platform and the full names ("Amiga OCS, HiRes Interlaced (PAL) — 640×512"). The canvas presets are left as they are (their Amiga sizes match the profile's).
    - Overscan not added: there is no one size (it depends on the monitor and the user's Overscan preferences; Deluxe Paint offered several). Add sizes when a source settles them.
    - Tests: `tests/unit/test_amiga.gd` (12): modes, screens and aspects, presets agree, starting palette, palette checks, clashes and Fix Clashes, strict mode, conversion choosing a palette or keeping one that fits, the New dialog, the Amiga submenu, two profiles of one platform under headings. The Spectrum and C64 menu tests now go through their submenus.
- [x] **M7-16** Super-HiRes and Super-HiRes Interlaced (ECS, not OCS: Super Denise, A500+/A600/A3000): 1280 wide, 4 colours. Check the colour depth in the ECS Hardware Reference Manual: if it is 2 bits per channel (64 colours), Palette.BIT_DEPTHS (3, 4, 6, 8) needs a 2. A drawing 1280 wide needs the zoom and canvas checked at those sizes.
    - Checked: the Hardware Reference Manual's ECS appendix ("SuperHires Mode and Denise Color Registers") gives only 2 bits of red, green and blue per Super-HiRes pixel, a palette of 64 colours, and at most 2 bitplanes (DMA bandwidth is saturated); 1280×200 NTSC, 1280×256 PAL.
    - `core/targets/amiga/amiga_ecs_profile.gd` (AmigaEcsProfile, id `amiga_ecs`, "Amiga ECS", platform "Amiga", after OCS): modes `superhires` and `superhires_laced`, PAL 1280×256 / 512 (aspect 0.27 / 0.54), NTSC 1280×200 / 400 (0.21 / 0.42); 4 entries at 2 bits, IndexLimitRule(4); new documents start with 4 greys (0, 85, 170, 255). Decided: ECS holds only the modes it adds; the OCS modes (which ECS shows too) stay under Amiga OCS, both in the Amiga submenu. `AmigaProfile.make_mode()` builds the modes of both (bits and starting palette as arguments).
    - `Palette.BIT_DEPTHS` gains 2 (palette editor "2 bits"; .pforge reads it, no format change since older files never hold it).
    - Canvas: `Document.MAX_SIDE` 1024 → 1280 and `MIN_PIXEL_ASPECT` 0.25 → 0.2 (NTSC Super-HiRes pixels are 0.21); the GDD updated. New, Resize Canvas, Scale Image and import follow MAX_SIDE. Zoom: unchanged; at zoom 1 a Super-HiRes canvas is 1280×948 screen pixels with true pixel shapes (4 × taller than wide), so a smaller window pans, as XGA does; the 1× preview scales down by itself. Zooming out below 1 is not offered (would need fractional zoom).
    - Tests in `tests/unit/test_amiga.gd` (16 in all): ECS modes, sizes and aspects, starting palette and 2-bit checks, a 2-bit document saved and read, conversion to Super-HiRes with no clashes, canvas layout at zoom 1, the Amiga submenu with both profiles under headings; `test_palette` (2-bit snap), limit tests moved to 1280.
- [x] **M7-17** Extra Half-Brite (LowRes, 6 planes): 64 colours, where entries 32-63 are entries 0-31 at half brightness (each channel shifted right one bit). Those 32 are derived and locked, and follow when 0-31 change. Reading EHB ILBM already works (M5); it should open as this mode.
    - `core/targets/amiga/extra_half_brite_mode.gd` (ExtraHalfBriteMode, a TargetMode): Amiga OCS modes `ehb` "Extra Half-Brite" and `ehb_laced` "Extra Half-Brite Interlaced" (EHB works interlaced too), LowRes screens, 64 entries at 4 bits, IndexLimitRule(64), starting from DB32 and its halves. derive() always gives 64 entries (missing sources black), half() shifts each 4-bit channel (0xF → 0x7). `AmigaProfile.screens_of()` and `set_up()` now build every Amiga mode.
    - Framework: `TargetMode.derived_from(index)` (source or -1), `free_colors()`, `follow_order(order)` (made entries follow their sources through a reorder; empty when a made entry itself would move). palette_for() quantizes only the free entries (32) when converting, the halves are then made.
    - Editor: `EditorSession.derived_source(index)` and `with_derived(colors)`. Editing a made entry is refused ("Entry 40 is made from entry 8 by the machine: change entry 8 instead."), live previews included; every palette command goes through `_push_palette()`, which makes the halves again (PaletteCommand gains colors_after() / set_colors_after()), so edits, gradients, ramps, resizes, bit depth and replaced palettes keep them; gradients and ramps reaching a made entry are refused; moves and swaps take the halves along (and their pixels when remapping); sorting leaves the made entries out of the range. The palette editor shows "Made from entry N" and keeps the picker on the made colour.
    - Import: `IndexedPicture.display_mode` (the ILBM's CAMG, -1 without one; IlbmCodec sets it). `TargetProfile.target_of(picture)` names the mode and screen a common-format picture was made for; AmigaProfile answers for CAMG's EHB bit (0x80) with 64 colours at an EHB screen size. `PictureImport.target_of()` / from_contents() then give the document the target, the mode's palette (halves made at 4 bits, where the reader halved 8-bit values: 0x7F becomes 0x77) and the screen's pixel aspect. M7-18 extends target_of() to the other CAMG modes.
    - Tests: `tests/unit/test_amiga_ehb.gd` (15): modes, half rule, starting palette, palette checks and fitting, edits and refusals, live previews, gradients and ramps, moves and swaps with pixels, sorting, replaced and resized palettes, conversion, opening an EHB picture (and not other sizes or modes), the reader keeping CAMG, the New dialog.
- [x] **M7-18** Native ILBM for the profile: `CAMG` with the mode ID (LORES 0x0, HIRES 0x8000, LACE 0x4, SUPERHIRES 0x8020, EHB 0x80, HAM 0x800, with the PAL 0x21000 / NTSC 0x11000 monitor ID), the mode's number of planes (not the palette's), the colour map at 4 bits per channel. Opening an ILBM with `CAMG` sets the profile and mode. At most 6 planes, no mask plane unless asked; warn about what Deluxe Paint cannot show (Smooth cycling, palette blending). Round-trip test.
    - `core/targets/amiga/amiga_ilbm_format.gd` (AmigaIlbmFormat, "Deluxe Paint ILBM", .iff; an exporter of both Amiga OCS and ECS, every mode): BMHD with the mode's planes (5 LowRes, 4 HiRes, 6 EHB, 2 Super-HiRes) and the screen's aspect, no mask plane (clear pixels are written as the background), CMAP of the mode's colour registers (`free_colors()`: EHB 32) at 4 bits per channel stored as 0xNN (n × 17, which old readers take as 4-bit and new ones as exact 8-bit; the 8-bit flag off), padded with black; CAMG = `AmigaProfile.camg_of(mode, screen)` (CAMG_MODES bits | PAL 0x21000 or NTSC 0x11000: HiRes Interlaced PAL 0x29004, EHB NTSC 0x11080, Super-HiRes Interlaced NTSC 0x19024); CRNG ranges. Refuses another size and pixels past the mode's colours ("N pixels use entries past the first 16: Image > Fix Clashes mends them.").
    - `IlbmCodec.WriteOptions` (planes, colour map length and 4-bit depth, display mode, mask allowed); IlbmCodec.write() without options is as before.
    - Framework: `TargetExporter.keeps_cycling` and `warnings()`; `AttributePicture.screen_id`, `ranges` and `blended`, filled by `EditorSession.export_target()` (ranges from PictureExport.ilbm_cycling(): layers cycling different ranges or Ping-pong ranges leave them out, with a warning); warnings go to export_warnings like other exports. The ILBM warns about Smooth ranges (Deluxe Paint cycles them as Step), palette blending (the active palette is kept), colours finer than the mode's bit depth (rounded) and derived entries that do not match (left to the machine).
    - Reading: no reader of its own. `AmigaProfile.mode_of_camg()` (HAM LowRes from M7-20, HiRes HAM none; EHB; HIRES with or without SUPERHIRES; LACE; the monitor ID is ignored, older files have none) and `target_in(profile, picture)`: the mode must be the profile's, the size one of its screens, and no pixel past its colours; both Amiga profiles answer target_of() with it, so any ILBM (ours, Deluxe Paint's) opens with its target, palette fitted (4 bits, EHB halves) and the screen's aspect. Other sizes (overscan) open without a target.
    - "No mask plane unless asked": the target export has no options yet, so it never writes one; File > Export Picture's ILBM still writes masks.
    - Tests: `tests/unit/test_amiga_ilbm.gd` (9): display modes both ways, chunk contents for four modes, byte-exact round trips of all 16 Amiga screens (random pixels, an edited colour, a range; palette, pixels, target, aspect, ranges back), background for clear pixels, refusals, warnings, Ping-pong left out, opening by CAMG and size (ECS too, not past the colours), the export menu.
- [x] **M7-19** Bitplane view (the Amiga's attribute view, on M7-05): show one plane or all, and which entries a layer really uses compared with the mode's limit.
    - `core/targets/views/bitplane_view.gd` (BitplaneView, generic per pixel, `BitplaneView.all_of(planes)`): "Bitplanes" (`bitplanes`: each pixel's index as a grey, 0 black, the mode's last entry white, entries past the planes red) then "Plane 0".."Plane N-1" (`plane_N`: white where the bit is set). Fields Index, Plane 0..N-1; the status bar says "Index 21, planes 10101" (highest plane first), "Plane 2: 1 (index 21)" or "Index 40: past the 5 planes". Not paintable: the pixels are the planes, so the Attribute tool stays greyed out on the Amiga. Every Amiga mode has them (`AmigaProfile.set_up()`): 5 planes LowRes, 4 HiRes, 6 EHB, 2 Super-HiRes; View > Choose Attribute View lists them.
    - Entries used: `AttributeView.reports_usage`; with such a view shown the status bar adds the active layer's usage against the mode: "Sky: 23 of 32 entries, highest 30 (5 planes)" or "Sky: 35 entries, 3 past the first 32". `EditorSession.entry_usage(layer)` (256 flags, kept per layer until its pixels, the layers or the size change) and `describe_entry_usage(layer)`. Counting a layer: 2 ms at 320×256, 16 ms at 1280×512 (M1), once per change.
    - Tests: `tests/unit/test_amiga_bitplanes.gd` (7): views per mode, values and descriptions, drawing, not paintable, usage counts following the pixels, the status text, the View menu.
- [x] **M7-20** HAM6 (stretch, LowRes only): 16 base colours; every other pixel takes the colour of the pixel to its left (the background colour at the start of a line) with one channel (R, G or B) changed. Clash overlay and strict mode for that rule; auto-fix converts a picture to HAM by choosing, for each pixel, a base colour or a change to one channel. Reading HAM ILBM (refused today) and writing it. Pixels are still palette indices, so how a HAM picture is held (more than 256 colours) must be decided first.
    - Decision: colours plus a rule. Pixels stay palette entries (up to 256 at 4 bits per channel); entries 0-15 are the base colours; a pixel clashes when its colour is no base colour and differs from its left neighbour's in two or three channels (a row starts from entry 0, COLOR00). Overlay, strict mode, Fix Clashes, conversion and painting work as on the other machines. A HAM ILBM showing more than 256 colours is reduced to 256.
    - Modes `ham` and `ham_laced` of Amiga OCS ("HAM", "HAM Interlaced", LowRes sizes, CAMG 0x800 / 0x804 with the monitor): `core/targets/amiga/ham_mode.gd` (HamMode: 256 colours, 4 bits, DawnBringer 32 to start, 6 planes in the file, views HAM Codes then the planes).
    - Rules see colours: `TargetRule.uses_colors`, and check(), refusal() and judge() take the palette's colours (optional, every other rule ignores them); TargetCheck, ClashTracker (which also checks everything again when the palette changes, if a rule uses colours) and StrictGuard pass them.
    - `core/targets/rules/ham_rule.gd` (HamRule): check() in runs per row; places() a pixel either side (a change can break or mend the pixel to its right); strict mode refuses a write that breaks its pixel, or the one to its right, while it kept the rule (HamJudge keeps the palette's lookup for the stroke); fix() left to right, each broken pixel taking the nearest entry (OKLab) it can reach from its left, going on past the area while pixels it broke need it; convert() the same from full colour. `encode_row()` / `decode_row()` (HAM6 codes: 0-15 base, 0x10 blue, 0x20 red, 0x30 green) and `palette_for_picture()`: 16 base colours quantized for the picture, then the colours an unconstrained HAM encoding changes to most often, up to 256.
    - Converting to HAM always chooses the picture's own palette (HamMode.palette_for()): the document's palette is replaced, unlike the other Amiga modes. No dithering: HAM is converted pixel by pixel whatever is chosen. About 0.6 s at 320×200 (M1).
    - `core/targets/amiga/ham_codes_view.gd` (HamCodesView, "HAM Codes"): each pixel's code as the file keeps it, base white, red, green or blue changes in that colour, broken pixels black; the status bar says "Base 5", "Red 7 (code 39)" or "Breaks HAM". Not paintable.
    - ILBM: AmigaIlbmFormat writes HAM rows as codes (6 planes, CMAP of 16 registers) and refuses pixels that break HAM ("N pixels break HAM: Image > Fix Clashes mends them."). IlbmCodec reads HAM6: entries 0-15 the base colours, then the colours shown, in order met; above 256 colours it gives full colour with the warning "The HAM picture shows more than 256 colours: it is reduced to 256, so it no longer keeps to HAM." (the picture then opens without its target). HAM8 (8 planes, AGA) is refused.
    - Test runs have time limits (tools/run_tests.sh: each step, 240 s for the whole suite, 90 s for one suite, TEST_TIMEOUT to change; gdUnit's test_timeout_seconds 30 in project.godot).
    - Tests: `tests/unit/test_amiga_ham.gd` (16): modes, keys and channels, runs and messages, base entries only, places, strict mode against checking over random writes, fixing (whole and part of a row), codes both ways, the codes view, clashes after palette edits, converting (no clashes, 4 bits, at most 256 entries, HAM changes used, time), the file's chunks and colours read back, refused export, reading HAM and more than 256 colours. HAM added to the Amiga round trips of `test_amiga_ilbm.gd`.
- [x] **M7-21** Round-trip check: exports opened in Deluxe Paint (in an emulator such as WinUAE / FS-UAE) for each mode, written up with M7-14's procedure.
    - Decision: the exports are opened by the Amiga's own ILBM reader (Workbench 3.1 MultiView, ilbm.datatype), not Deluxe Paint. Driving Deluxe Paint needs clicks in its requesters ("Choose Screen Format", "change format?", the file requester), so the Mac's input control, which macOS 27 gives only with "System & App Protection Override" (full control of the computer): declined. Deluxe Paint III (the disks at hand) also cannot load HAM ("Sorry -- HAM pictures can't be loaded") and predates Super-HiRes.
    - `tools/check_amiga_amiberry.gd`, run by `tools/run_emulator_checks.sh` with AMIBERRY_BIN, AMIGA_KICKSTART (3.1), AMIGA_WORKBENCH and AMIGA_STORAGE (Workbench 3.1 disks). Ten cases, one per mode (scene or pattern, PAL or NTSC); OCS modes on an A500 (OCS), Super-HiRes on an A500+ (ECS), both with Kickstart 3.1 (MultiView needs OS 3.0; 2.04 has no ILBM reader). Boots a folder unpacked from the Workbench disk with its own startup-sequence (monitors, invisible pointer through pointer.prefs and IPrefs, `MultiView case.iff SCREEN BACKDROP`), captures Amiberry's window (`screencapture`, Screen Recording only; `tools/amiga_window.swift` finds it), converts Display P3 to sRGB, finds the picture's scale and offset and compares every pixel. Amiberry: `--model` before `-r`, nearest scaling, `gfx_linemode=double2` for interlace (else one field doubled), Super-HiRes output for ECS (else pixel pairs merge).
    - Result 2026-12-18 (Amiberry 5.6.1): all 10 cases match pixel for pixel; AMIGA_DAMAGE=1 (entry 1's red changed in the CMAP) fails by exactly the damaged pixels, EHB also by the half-bright copies the chips derive. About 3.5 minutes.
    - Tools: `tools/adf_extract.py` (list, print or extract an OFS/FFS .adf), `tools/scp_to_adf.py` (SuperCard Pro flux images of DD disks to .adf; revolutions decoded joined, so the sector across the index comes out whole; checksums checked).
    - `tools/run_emulator_checks.sh` limits each check's time (C64 300 s, Spectrum 120 s, Amiga 1200 s; CHECK_TIMEOUT).
    - Still to do by hand: open the exports in Deluxe Paint III (LowRes, HiRes, Interlaced, EHB) and Deluxe Paint IV (HAM) with a mouse, and save them back.
    - Found on the way: converting to Super-HiRes Interlaced (1280×512) takes over 100 s.

### VGA (PC, fourth)
VGA has no attribute cells either: the limits are the number of colours and the DAC's 6 bits per channel (64 levels, 262,144 colours). The palette is free: the BIOS default (built-in "VGA mode 13h default", 6-bit) is only where it starts. The 256-colour modes are where PC colour cycling lived (Deluxe Paint IIe and Deluxe Paint Animation, and games rotating DAC entries), so cycling needs nothing new.

| Mode | Size | Colours | Pixel aspect | Memory |
| --- | --- | --- | --- | --- |
| 13h (MCGA/VGA) | 320×200 | 256 | 0.83 | linear, one byte per pixel |
| Mode X (tweaked) | 320×240 | 256 | 1.0 | unchained, 4 planes |
| 320×400 (tweaked) | 320×400 | 256 | 1.67 | unchained, 4 planes |
| 360×480 (tweaked) | 360×480 | 256 | 1.78 | unchained, 4 planes |
| 12h | 640×480 | 16 | 1.0 | planar, 4 planes |

Aspects are for a 4:3 display, (4 / width) ÷ (3 / height), as the existing presets have them (13h 0.83, VGA 640×480 1.0).

- [x] **M7-22** VGA profile, mode "13h": 320×200, 256 entries at 6 bits per channel, free palette starting from "VGA mode 13h default", no cell rules (the palette check flags colours that need more than 6 bits; fitted_palette() snaps them). The New dialog and Image > Target offer it; converting a full-colour picture is mapping and dithering to the 256 colours.
    - `VgaProfile` (core/targets/vga/), id "vga", named "PC VGA" on the platform "PC": its own submenu in Image > Target and heading in the New dialog. Mode id "13h" ("Mode 13h"), one screen "Screen" 320×200 at aspect 0.83; colors 256, bit_depth 6, start_palette "VGA mode 13h default". No rules or attribute views: clashes, Fix Clashes and strict mode simply find nothing; only palette_problems applies. Exporters wait for M7-25.
    - tests/unit/test_vga.gd (10 tests); the platform and menu lists in test_amiga.gd and test_zx_spectrum.gd now end with "PC".
- [x] **M7-23** Tweaked 256-colour modes: Mode X 320×240, 320×400 and 360×480 (table above), same colours as 13h. Check each size and aspect against real hardware references before adding; a 360-wide canvas needs the zoom checked.
    - Three more modes in `VgaProfile`, each one screen "screen" of 256 colours at 6 bits starting from "VGA mode 13h default": "Mode X" (mode_x, 320×240, 1.0), "Tweaked 400" (tweaked_400, 320×400, 1.67), "Tweaked 360" (tweaked_360, 360×480, 1.78). `VgaProfile.make_mode()` builds every mode, `aspect_of()` gives (4 / width) ÷ (3 / height) to two places (13h 0.83, as the canvas preset).
    - Checked against the references: Abrash's Graphics Programming Black Book, chapters 47-49 (Mode X: 320 pixels on the 480-line 60 Hz timing, lines doubled, square pixels; 320×400: 13h with line doubling off, 70 Hz; 360×480: the 28.322 MHz clock over the 640-pixel width, 60 Hz). All fill a 4:3 display.
    - Zoom: 360×480 at 1.78 shows 640.8×480 at zoom 1 (wide pixels stretch across), 320×400 533×400, Mode X fits twice in 640×480. Tested with CanvasLayout. No new canvas presets: the target gives the size.
    - tests/unit/test_vga.gd: 3 more tests (sizes and aspects with new documents, zoom, converting to Tweaked 360 with Floyd-Steinberg) and the PC submenu lists the 4 modes.
- [x] **M7-24** Mode 12h: 640×480 in 16 colours of the 262,144 (16 entries at 6 bits; on the hardware 16 attribute registers point into the DAC, which for a picture is 16 free colours), starting from the built-in "EGA default" palette. An IndexLimitRule (no index past 15) gives the clash overlay, strict mode and Fix Clashes.
    - `VgaProfile` mode "12h" ("Mode 12h"), last in the PC submenu: one screen 640×480 at 1.0, colors 16, bit_depth 6, start_palette "EGA default" (fitted, so the document's copy is unlocked), `IndexLimitRule(16, "16 colours (4 planes)")`. `make_mode()` takes the number of colours and the start palette.
    - tests/unit/test_vga.gd: 7 more tests (the mode, the EGA start unlocked, palette problems and fitting to 16, clash and Fix Clashes, strict refusal, converting with its own 16 colours, an EGA palette kept).
- [x] **M7-25** Native formats for the profile (TargetExporters):
    - Deluxe Paint IIe LBM: IFF "PBM " (one byte per pixel, `BMHD`, `CMAP`, `CRNG` cycling). Reading PBM already works (M5); writing it is new. Opening a 320×200 PBM sets the 13h target.
    - Raw screen dump: 64,000 bytes of pixels for 13h (as code copies to A000:0000), with a 768-byte `.pal` of 6-bit values (0-63, as written to the DAC ports). Mode X and 12h dumps are plane by plane; decide whether to offer them.
    - PCX (exists, M5): check that the 256-colour palette is the 6-bit values × 4, as VGA programs expect.
    - Round-trip tests for each.
    - Done. `VgaPbmFormat` ("Deluxe Paint LBM", .lbm, 256-colour modes): `IlbmCodec.WriteOptions.chunky` writes FORM "PBM " (8 planes, ByteRun1 rows padded to even, no mask, no CAMG), CMAP 256 entries, CRNG; BMHD aspect from the exact 4:3 ratio (`VgaProfile.exact_aspect()`: 5:6 for 13h, 1:1, 5:3, 16:9). Reading: `IndexedPicture.chunky` marks a PBM; `VgaProfile.target_of()` gives a PBM of a 256-colour mode's size that mode (320×200 → 13h). A PBM CMAP whose bytes all have the low 2 bits clear (Deluxe Paint's v × 4, white 252) and no 8-bit flag is widened back to v × 255 / 63, so it opens at exact 6-bit colours.
    - `VgaRawFormat` ("Raw screen dump", .raw, every mode). Decided to offer all modes: 13h linear (64,000 bytes); Mode X / Tweaked 400 / Tweaked 360 unchained, plane p = pixels with x mod 4 = p, row by row, plane 0 first; 12h 4 bitplanes of 80 bytes a row, plane 0 first (153,600). New `TargetExporter.companions()` writes the .pal beside it (EditorSession.export_target, same base name): 768 bytes of 0-63; 12h's 16 colours at the DAC registers the BIOS default attribute registers name (0-5, 20, 7, 56-63), so a viewer loads all 768 bytes. `VgaRawFormat.undump()` inverts the dump (tests; no import: the dump has no header).
    - `VgaPcxFormat` ("PC Paintbrush PCX", every mode): 8-bit for the 256-colour modes, `PcxCodec.write_planar()` (1 bit × 4 planes, colours in the header) for 12h. Checked: colours are written as 8-bit values of the 6-bit colours (round(v × 255 / 63)); value >> 2 gives v back for every level (tested for all 64), which is what VGA programs do, and the file stays exact for 8-bit readers. Not v × 4 itself, which would read back as 252 for white elsewhere.
    - Formats that keep no cycling now warn "<format> keeps no colour cycling: the file has the active palette." (EditorSession.export_target, for every profile) when the document has cycle ranges.
    - tests/unit/test_vga_files.gd: 13 tests.
- [x] **M7-26** Round-trip check: exports opened in Deluxe Paint IIe / Deluxe Paint Animation under DOSBox, cycling included, and a raw dump shown by a small DOS viewer; written up with M7-14's procedure.
    - Automated part done (2026-12-18): `tools/check_vga_dosbox.gd` (in tools/run_emulator_checks.sh with DOSBOX_BIN). Raw dumps and .pal of every mode shown by VGAVIEW.COM (tools/vga_view.s, assembled with mingw-w64's GNU as: mode set, tweaked registers per Abrash, DAC load, plane-by-plane copy) under DOSBox 0.74-3-3 (vgaonly, OpenGL output) and compared pixel for pixel: all 10 cases match (13h bands/scene/pattern, Mode X, 320×400, 360×480, 12h). VGA_DAMAGE=1 fails by exactly entry 1's pixels. docs/EMULATOR_CHECKS.md has the write-up and findings (surface output swaps channels on macOS 27; OpenGL capture needs no P3→sRGB conversion; DOSBox shows red/blue at 5 bits).
    - Findings for the Deluxe Paint part: the Deluxe Paint II v1.0 disk (1988) saves planar ILBM (256 colours as 8 planes, 8-bit CMAP), most likely cannot read PBM (that came with IIe), and ignores a picture on the command line; PixelForge reads all 24 of its sample LBMs. Deluxe Paint Animation (PBM, 320×200) needs its interactive installer. The check in the Deluxe Paint editors (LBM, PCX, cycling) was later automated in M7-28.
    - Deluxe Paint Animation part automated (2026-12-19). The install runs with no hands: the 4 disks unpacked into one folder (they are told apart by DA1-DA4 folders, so no disk change is asked), and `tools/key_feed.s` (KEYFEED.COM, a resident key feeder on INT 1Ch that fills the BIOS keyboard buffer from a script) answers its prompts. Its PLAY.EXE shows LBMs from the command line (`PLAY -dt 600 CASE.LBM`). It needs `cycles=fixed`: at max it shows black. It works only in 320×200.
    - `check_vga_dosbox.gd` with DPA_PLAY: 6 more cases, 13h scene/pattern/cycle as PBM and as Deluxe Paint II ILBM (M7-27). All match pixel for pixel. The cycle cases (Forward 32-63 at 4/s) match exactly at an offset in two captures 2 s apart, 8-9 steps in PixelForge's direction. VGA_DAMAGE=1 also damages the LBM's CMAP: it fails by exactly entry 1's pixels. All 16 cases pass.
    - Planar ILBM for the PC moved to M7-27; the check in the Deluxe Paint editors moved to M7-28.
- [x] **M7-27** Deluxe Paint II's planar ILBM for PC VGA (found in M7-26: Deluxe Paint II v1.0 saves 16- and 256-colour PC pictures as planar ILBM, not PBM):
    - Write it: a "Deluxe Paint II ILBM" TargetExporter for 13h (8 planes) and 12h (4 planes), no CAMG, CMAP at 8 bits from the 6-bit colours, CRNG ranges, BMHD aspect 5:6 / 1:1 as Deluxe Paint II writes it, so Deluxe Paint II (`dp f`, `dp k`) can load it.
    - Read it: a planar ILBM without CAMG whose size and colours fit a VGA mode opens in that mode (320×200 with up to 256 colours → 13h; 640×480 with up to 16 → 12h), as Deluxe Paint II's samples MOVIN.LBM and PROFITS.LBM would. Make sure older Amiga ILBMs without CAMG are not taken for the PC: decide which sizes and plane counts are PC-only (8 planes at 320×200 cannot be OCS/ECS; 640×480 is no Amiga screen).
    - Round-trip tests, and the by-hand check in Deluxe Paint II under DOSBox (docs/EMULATOR_CHECKS.md).
    - Done in code (2026-12-19). `VgaIlbmFormat` ("Deluxe Paint II ILBM", .lbm, 13h and 12h): planes from the mode's colours (8 / 4), `colors` = the mode's, no mask, no CAMG, CMAP at 8 bits (v × 255 / 63, as Deluxe Paint II's samples: 170, 85), BMHD aspect 5:6 / 1:1 and page = picture. Deluxe Paint II has 4 ranges: the first 4 are written with a warning past that, and `IlbmCodec.WriteOptions.cycle_slots` pads to 4 CRNG (unused 0-0, rate 2730) as its files have. The CMAP_OK flag is kept (Deluxe Paint II writes 0 there): without it a palette of only DAC 0/4/8 values would read back as 4-bit Amiga colours. Warnings shared with the PBM (`VgaPbmFormat.deluxe_paint_warnings()`).
    - Reading: `IndexedPicture.bitplanes` (BMHD planes of a planar ILBM). `VgaProfile.target_of()`: no CAMG and 320×200 in 7-8 planes → 13h (OCS/ECS show at most 6; AGA writes CAMG); 640×480 in 1-4 planes → 12h (no Amiga screen is 640×480). 320×200 in up to 6 planes stays without a target (NTSC LowRes makes the same files); other sizes too (DP II has no tweaked modes). Checked on Deluxe Paint II's samples: MOVIN, PROFITS → 13h, BLUPRINT (1 plane) → 12h, the 16-colour 320×200 ones none.
    - Two .lbm formats in 13h: export picks by extension only, so `EditorSession.export_target(path, format_id)` and `target_format_for()` (the chosen format when its extension is the path's or the path names no format; else the first with the extension: the PBM). The export dialog gets a "Format" option (FileDialog.add_option) when the target's formats share an extension (`target_formats_share_extension()`); Godot's FileDialog cannot tell which of two `*.lbm` filters was picked.
    - tests/unit/test_vga_ilbm.gd: 9 tests; test_vga_files.gd's format lists updated.
    - 13h ILBM checked in DOSBox by Deluxe Paint Animation's PLAY (M7-26 cases 13h_*_ilbm, cycling included): pixel for pixel.
    - Mode 12h's ILBM (PLAY works only in 320×200) and Deluxe Paint II's editor: moved to M7-28.
- [x] **M7-28** PC VGA exports in the Deluxe Paint editors (left over from M7-26 and M7-27; automated in the DOSBox check, docs/EMULATOR_CHECKS.md, "PC VGA in the Deluxe Paint editors"):
    - Deluxe Paint II (`dp f`, `dp k`): load the 13h and 12h Deluxe Paint II ILBM, check pixels, palette and cycling (Tab), save back and open the result in PixelForge (same mode, pixels and colours). The 12h ILBM is checked nowhere else in an emulator.
    - Deluxe Paint Animation (installed, ~/DOSBox/DPA): load the 13h PBM in its editor, the same checks, save back.
    - By hand, or automated with a scripted mouse driver: a resident INT 33h handler replaying moves and clicks, as KEYFEED does for keys (tools/key_feed.s). Deluxe Paint II asks for a Microsoft-compatible mouse driver, so it reads the mouse through INT 33h. Try first whether it follows a scripted pointer.
    - Record the result in docs/EMULATOR_CHECKS.md's table.
    - Done (2026-12-19), automated. `tools/mouse_key.s` (MOUSEKEY.COM): a resident scripted mouse and keyboard. It answers INT 33h (position, buttons, counts, motion) and calls the program's event handler (0Ch, 14h) on each scripted move or click; other calls and every move also go to DOSBox's driver, so its pointer follows. Keys go into the BIOS buffer as KEYFEED's. Deluxe Paint II and Animation use only the event handler (calls 0, 4, 7, 8, 0Ch, 0Fh, 13h; logged with MOUSEKEY's op 5).
    - `tools/check_vga_dosbox.gd`: cases dp2_13h_ilbm, dp2_12h_ilbm, dpa_13h_pbm, run when DP2_DIR / DPA_DIR name the installs (DPA_DIR also gives DPA_PLAY). Script written by `MouseScript`: load (`l`, Enter), F10, pointer parked, capture with cycling off (exact, pointer corner not compared), Tab, two cycling captures (as the PLAY cases), Tab, F10, save as BACK.LBM (DP II: File menu by drag; DA: Shift+S), then BACK.LBM opened in PixelForge: same mode, pixel indices, colours and range. `_capture_offset` now finds the picture's place and the offset together (12h's range cycles 14 of 16 colours). 12h's range is 2-15 at 2 a second: 8 entries at 4 a second turn once in the 2 s between captures.
    - PCX too (dpa_13h_pcx): Deluxe Paint Animation's load requester switched to PCX (a click on its radio button), no cycling (Tab skipped: its own default ranges would turn the picture), saved back as BACK.PCX. PixelForge opens a PCX without a target, so the read-back compares indices and colours >> 2. Deluxe Paint Animation writes the PCX palette byte for byte as PixelForge does.
    - Found: Deluxe Paint Animation saves each 6-bit level v as v × 4 + 3 (23 for 5), which PixelForge's import rounded up a level (145 of 256 colours). VGA pictures now open as the DAC takes them, each 8-bit value >> 2 (`TargetProfile.file_colors()`, `VgaProfile.file_colors()`); pictures without a target keep their 8-bit colours. Unit tests in test_vga_ilbm.gd (PBM and ILBM with DA's colour map; no target).
---

## Later (deferred in GDD)

- [x] **L-04** Reduce colours: remove N entries, the pixels going to the nearest kept colour. Done 2026-12-19.
  - Palette editor row **Reduce by** (1 to size − 2) with a **Reduce** button; status "Removed N entries: M left."
  - `PaletteOps.reduction()` merges entries greedily. Each step merges the entry whose removal costs least (its pixels × squared OKLab distance to its nearest live entry) into that entry, adding its pixels to the survivor. Unused entries and repeats cost 0 and go first; ties go to the closer pair, then the later entry. `usage()`, `kept_entries()` and `reduction_table()` give the counts, the survivors and the compacting remap table.
  - `EditorSession.reduce_palette(count)`:
    - one undo step "Reduce Colours": a PaletteCommand (remap + `reduce_others` on the blended palettes of the same size) plus a RangesCommand per changed range set;
    - pixels, primary, secondary and background follow;
    - entries in any cycle range (the document's and each layer's own) are kept, and the ranges are renumbered;
    - reference layers do not count as use.
  - Refused: locked or busy palette; fixed machine palette; derived entries (EHB); fewer than 2 left; more than the entries outside ranges.
  - Tests: tests/unit/test_reduce_colors.gd (11). Manual: Colours and palettes.
- [x] **L-08** Research better dithering when converting to a target (M7-06 Convert with Dithering) and when importing a picture with more than 256 colours. Done 2026-12-19; the ideas not tried yet moved to N-01 (next release).
  - **Today:**
    - Methods (`ColorMapper.Dithering`):
      - **None**: nearest colour;
      - **Ordered**: Knoll-style plans, each colour's 16 mixing entries darkest first, picked by the Bayer 4×4 threshold;
      - **Floyd-Steinberg**: serpentine, limited to the cell's colours;
      - **Checkerboard (selective)**: half-and-half mixes of two near colours only; flat near palette colours, no dithering at sharp or see-through edges.
    - **Prepare for dithering**: averaging downscale, contrast +20%, saturation +10%; on import also hard edges.
    - **Cell targets** (`CellColorsRule.convert`, Spectrum and C64): each cell picks its colours by a mix cost, the OKLab distance to the nearest mix of two candidate entries plus `MIX_NOISE` (0.25) × share × (1 − share) × the pair's spread, then dithers inside them. Every combination is tried up to `COMBINATION_LIMIT` (600), otherwise one entry at a time.
    - **Shared colours:**
      - the C64 multicolour background is the document's background index, free in every cell, never chosen for the picture;
      - the Spectrum's BRIGHT is per cell, taken with the chosen pair.
    - **HAM:** conversion does not dither.
  - **Done (2026-12-19):**
    - **Bench:** `tools/check_dithering.gd` draws five test pictures (gradients, a painted scene, a noise terrain, pixel art with outlines, thin lines). It converts them to the Spectrum, C64 hires, C64 multicolour and Amiga 32 (its own palette) with every method. For each result it prints:
      - **error**: the OKLab difference when source and result are both blurred (binomial 5×5, linear light), ×100;
      - **grain**: the noise added, ×100;
      - **time**.
      It also writes one sheet per target (`--out=DIR`, `--only=WORD`). About 2.5 minutes in all; not part of run_tests.sh.
    - **Mixing in linear light:** pixels seen together average their light, not their OKLab values (half black, half white looks like sRGB 188, not 119). Knoll plans, Floyd-Steinberg error, the checkerboard's midpoint and the cells' mix cost now add and average in linear light, and still match in OKLab (`Oklab.linear_of()`, `from_linear()`).
    - **Best of 4 per cell:** Ordered and Checkerboard dither each cell with its 4 best choices (`best_choices()`, `DITHER_TRIES`) and keep the one closest when blurred in linear light (3×3 within the cell). Floyd-Steinberg picks its cell colours the same way, judged by the ordered pattern.
    - **Cell-aware error diffusion:** a pixel aims no further than its cell's colours reach (per channel). Error a cell cannot show is dropped, not piled into the next cells.
    - **Results** (mean error, before → after):

      | Target | Ordered | Floyd-Steinberg | Checkerboard |
      |---|---|---|---|
      | Spectrum | 10.44 → 6.13 | 10.74 → 5.99 | 13.00 → 13.01 |
      | C64 hires | 7.15 → 6.19 | 7.11 → 6.27 | 8.53 → 8.28 |
      | C64 multicolour | 6.95 → 6.01 | 6.89 → 6.25 | 8.31 → 8.26 |
      | Amiga 32 | 1.20 → 1.02 | 1.15 → 0.99 | 1.53 → 1.53 |

      Grain is about the same. Cell blocks in dithered gradients (the Spectrum sunset) are gone.
    - **Cost:** cell conversion with dithering takes about 2-3× as long (Spectrum terrain Ordered 2.4 → 7.6 s), mostly building Knoll plans for 4 choices per cell.
    - **Working window** (`ui/dialogs/work_dialog.gd`, WorkDialog), so slow jobs do not look like a hang:
      - Convert to Target and the final full-size mapping of a truecolour import run on a worker thread;
      - an exclusive window shows what is being done, a moving bar and the seconds gone;
      - the job works on copies:
        - TargetConversion: `EditorSession.begin_target_conversion()` / `compute()` / `finish_target_conversion()`;
        - `TruecolorImportDialog.Placing`;
      - the session refuses edits until the job is finished, and a conversion for a document that was replaced meanwhile changes nothing;
      - headless runs (tests, tools) do jobs at once.
      - Tests: tests/unit/test_work_dialog.gd.
    - **Tests:** test_convert_target.gd (cells mix in linear light; best choices in order); test_truecolor_import.gd checks mixes in linear light.

---

## Next release

- [ ] **N-01** Dithering, round 2 (after L-08). Measure each change with `tools/check_dithering.gd` against the L-08 results, and keep it only if it also looks better on the sheets.
  - Speed: Knoll plans for 2- or 3-colour cells could be worked out directly instead of 16 nearest-colour searches; or cache plans across cells by colour pair.
  - `MIX_NOISE` (0.25) still steers the first guess: a grey cell's best first guess was white + red (pink) over black + white. The tries now catch it, but tuning it (or measuring noise perceptually) could make the first guess right more often, so fewer tries are needed.
  - Other error diffusion kernels (Atkinson, Sierra, Jarvis-Judice-Ninke), compared on the bench. Atkinson drops 1/4 of the error, which may suit cells.
  - Colours shared across cells chosen for the whole picture rather than cell by cell: the best C64 multicolour background (try all 16 and keep the least error; today it is the document's background, black), and Spectrum BRIGHT per region.
  - Other ordered patterns (Bayer 8×8, clustered dots, line patterns) anchored per cell, so patterns line up at cell edges.
  - Checkerboard barely changed: it only mixes near colours (MAX_SPAN), and on the Spectrum few are near. Look at what it should do there.
  - HAM: dithering that respects the one-channel change, e.g. error diffusion along the row.
  - Comparing against known converters on the same pictures, to see what reads best at 1× (and at the machine's aspect).
- [ ] **N-02** Import preview off the main thread: the truecolour import dialog still works out its After preview on the main thread whenever an option changes. It works on a reduced copy, so it is shorter than the final import (which runs on a worker thread since L-08), but Floyd-Steinberg on a big picture can still stall for a moment. Compute it in the background and show it when it is ready, dropping results for options that have changed since.
