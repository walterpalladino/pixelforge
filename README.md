# PixelForge

PixelForge is a palette-based pixel art editor in the spirit of Deluxe Paint. Every pixel holds a palette index, not a colour, so changing an entry recolours every pixel that uses it. Rotating a run of entries over time makes the picture move: *colour cycling*, the trick behind the waterfalls, fire and flickering lights of old games.

It also knows the screen modes of real machines (ZX Spectrum, Commodore 64, Amiga and PC VGA), checks a picture against their limits and writes their native file formats.

Built with [Godot 4.8](https://godotengine.org/). Version 0.1.0, MIT licence.

## Features

- **Indexed painting:**
  - palettes of 2 to 256 entries, with bit depths of 2, 3, 4, 6 or 8 bits per channel;
  - pencil, line, box, ellipse, fill, eraser, select by colour, move, text and eyedropper tools;
  - solid, dither and spray styles, dithered and range-gradient fills, symmetry and pixel-perfect lines;
  - selections with cut, copy and paste (the system clipboard too), flip, rotate and crop.
- **Colour cycling:**
  - up to 8 ranges per document or per layer, each forward, reverse or ping-pong, stepped or smooth;
  - playback, pause and scrubbing;
  - palette blending over time (e.g. day to night).
- **Layers:** up to 32, with Reference layers, locks and Text layers that keep their font.
- **Palettes:**
  - sorting, merging duplicates, finding unused entries and colour ramps;
  - built-in palettes: Game Boy, CGA, ZX Spectrum, C64, EGA, PICO-8, DB16, DB32, Amstrad CPC, NES and VGA;
  - palette files: JASC `.pal`, GIMP `.gpl`, Lospec `.hex` and Adobe `.act`.
- **Files:**
  - **Import:** PNG, GIF, ILBM (with its colour cycling), BMP, PCX, JPG, WebP and TGA.
  - **Export:**
    - pictures, as PNG, GIF, ILBM, BMP or PCX;
    - animated GIFs and sprite strips or grids, with frame timing in JSON;
    - truecolour PNGs and one PNG per layer;
    - a Godot scene that cycles in a game exactly as in the editor.
- **Look:** a retro theme inspired by Deluxe Paint (Retro or Dark), a pixel font, 100 % or 200 % UI scale, and every key rebindable.
- **Safety:** undo for every change (within a memory budget you set), and autosave with crash recovery.

## Retro targets

A target is a real machine's screen mode with its limits. PixelForge shows where a picture breaks them (clash overlay), can refuse strokes that would break them (strict mode), fixes broken cells, and shows the picture as the machine keeps it.

| Machine | Modes | Writes |
| --- | --- | --- |
| ZX Spectrum | 256×192, 2 colours per 8×8 cell, BRIGHT and FLASH | `.scr` screens |
| Commodore 64 | Hires, multicolour, hires and multicolour sprites | Art Studio `.art`, Koala Painter `.koa`, SpritePad `.spd`, raw sprite blocks |
| Amiga OCS and ECS | LowRes, HiRes, Interlaced, Extra Half-Brite, HAM, Super-HiRes; PAL and NTSC | Deluxe Paint ILBM `.iff` |
| PC VGA | Mode 13h, Mode X, 320×400, 360×480, Mode 12h | Deluxe Paint LBM (PBM), Deluxe Paint II ILBM, PCX, raw screen dumps with a `.pal` |

The machine files open again as documents for their target. Each target's exports are checked in emulators (VICE, ZEsarUX, Amiberry, DOSBox), and the PC VGA ones also in Deluxe Paint II and Deluxe Paint Animation. See [Emulator checks](docs/EMULATOR_CHECKS.md).

## Getting PixelForge

Builds for Windows, macOS (Apple silicon and Intel) and Linux are made by the [Build workflow](.github/workflows/build.yml) and published as [releases](https://github.com/walterpalladino/pixelforge/releases). Each archive has a README.txt with first-run notes:

- **macOS:** the app is not signed yet, so the first launch needs System Settings > Privacy & Security > **Open Anyway**.
- **macOS, optional:** the colour picker's eyedropper picks colours from the screen only with the **Screen Recording** permission. PixelForge warns once when the palette editor opens without it; everything else works without it.
- **Windows:** SmartScreen asks once: **More info**, then **Run anyway**.
- **Linux:** an `install.sh` adds the desktop entry, icon and file type.

The [manual](docs/MANUAL.md) covers everything, and is also in the app under Help. The `.pforge` file format is described in [docs/FILE_FORMAT.md](docs/FILE_FORMAT.md).

## Running from source

1. Install [Godot 4.8](https://godotengine.org/download) (the standard build; no .NET needed).
2. Clone the repository and open `project.godot` in Godot, or run it directly:

   ```sh
   godot --path .
   ```

The project uses the GL Compatibility renderer.

## Tests

The unit tests use [GdUnit4](https://github.com/MikeSchulze/gdUnit4) (in `addons/`). They run headless, under a time limit, in about a minute:

```sh
GODOT_BIN=/path/to/godot tools/run_tests.sh             # every test
GODOT_BIN=/path/to/godot tools/run_tests.sh res://tests/unit/test_palette.gd
```

The script imports the project, compiles every script with warnings as errors, then runs the suites. The [Tests workflow](.github/workflows/tests.yml) runs the same on every push to `main` and every pull request.

Two more sets of checks need more than a headless Godot:

- **GPU checks** (a window opens briefly): the layer shader against the palette, playback against the CPU compositor, the Godot export in a new game project, and performance.

  ```sh
  GODOT_BIN=/path/to/godot tools/run_gpu_checks.sh
  ```

- **Emulator checks:** each target's exports are shown in an emulator and compared pixel by pixel with what PixelForge shows. Each check runs when its emulator is given:

  ```sh
  GODOT_BIN=... VICE_BIN=... ZESARUX_BIN=... AMIBERRY_BIN=... DOSBOX_BIN=... tools/run_emulator_checks.sh
  ```

  What each one needs (Kickstart and Workbench for the Amiga, Homebrew's `mingw-w64` for the DOS helpers, your own installs of Deluxe Paint for the editor cases) is in [docs/EMULATOR_CHECKS.md](docs/EMULATOR_CHECKS.md).

## Building releases

```sh
GODOT_BIN=/path/to/godot tools/build_all.sh
```

This writes one archive per platform to `build/release`, with the notes from `packaging/`. It needs Godot's export templates. Pushing a tag `v<version>` (matching `config/version` in `project.godot`) runs the tests, builds the three archives on GitHub and makes a draft release whose notes are that version's section of [CHANGELOG.md](CHANGELOG.md). The step-by-step checklist and its pitfalls are in [docs/RELEASING.md](docs/RELEASING.md).

## Project layout

| Folder | Contents |
| --- | --- |
| `core/model` | Document, layers, palettes, cycle ranges, selections |
| `core/raster` | Drawing, dithering, fills, quantizing, OKLab, cycle maths, the compositor |
| `core/io` | `.pforge` documents, picture and palette codecs, JSON |
| `core/export` | Animated GIF, sprite sheets, Godot export |
| `core/view` | The layer shader and canvas views |
| `core/targets` | The retro targets: modes, rules, conversions, file formats |
| `editor` | Tools, commands, undo, selection, clipboard, the editing session |
| `ui` | Main screen, panels, dialogs, theme, shortcuts, settings, autosave |
| `assets` | Built-in palettes, the pixel font, icons |
| `tests` | Unit suites, test helpers, sample files, approved images |
| `tools` | Test, build and check scripts; small DOS helpers for the DOSBox checks |
| `docs` | The manual, the emulator checks and the release checklist |
| `packaging` | Per-platform first-run notes and Linux desktop files |

Each layer may use only the layers above it in this table, and `core/model`, `core/raster` and `core/io` use no scene nodes; a test enforces both. All GDScript is statically typed: no `:=`, no untyped `var`, no `Variant`.

The design document is in [resources/docs](resources/docs/), and the task list with each milestone's status in [TODO.md](TODO.md).

## Credits

- The pixel font is based on [font8x8](https://github.com/dhepper/font8x8) by Daniel Hepper and Marcel Sondaar (IBM VGA fonts), public domain ([licence](assets/fonts/font8x8-LICENSE.txt)).
- [GdUnit4](https://github.com/MikeSchulze/gdUnit4), MIT.
- Built with the [Godot Engine](https://godotengine.org/), MIT.
- The look follows Electronic Arts' Deluxe Paint. PixelForge is not affiliated with Electronic Arts.

## Licence

MIT. See [LICENSE](LICENSE).
