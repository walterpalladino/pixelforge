# The .pforge file format

PixelForge saves documents as `.pforge` files. This page describes **format 6**, the format of PixelForge 0.1.0, and how the format may change.

## Contents

- [Versions and compatibility](#versions-and-compatibility)
- [The ZIP archive](#the-zip-archive)
- [document.json](#documentjson)
- [Pixels](#pixels)
- [Version history](#version-history)
- [Changing the format](#changing-the-format)

## Versions and compatibility

Every file says which format it was written in: `format_version` in `document.json`, a whole number. PixelForge 0.1.0 writes **6**.

- **Older files open.** When PixelForge opens a file of an older format, it first upgrades its `document.json` step by step to the current format (`core/io/migration_chain.gd`), then reads it. Nothing is lost. The file on disk stays as it was until you save.
- **Newer files are refused.** A file whose `format_version` is higher than PixelForge knows opens with "This document was saved by a newer version of PixelForge."
- **Saving always writes the current format.**

The tests open a file saved in each older format, so every format keeps opening (`tests/data/v1_two_palettes.pforge` to `v6_release.pforge`). `v6_release.pforge` uses every feature of format 6. It was written once and is never replaced.

## The ZIP archive

A `.pforge` file is a ZIP archive:

| Entry | Contents |
|---|---|
| `document.json` | Everything but pixels and embedded files: see below. UTF-8 JSON. |
| `layers/NNN.rg8` | Each layer's pixels, `NNN` its place from the bottom (`000` is the bottom layer). See [Pixels](#pixels). |
| `references/NNN.png` | The full-colour picture of the Reference layer at place `NNN`, if it has one. |
| `fonts/<id>/<file>` | The files of each embedded font, under its id. |
| `thumbnail.png` | A small picture of the document, at most 256 × 256, to recognise the file by. Optional; nothing reads it but file previews. |

Saving writes the whole archive to `<name>.pforge.saving`, reads it back, and only then replaces the old file, so a failed save never damages the previous version.

## document.json

The top level is an object; *list* means a JSON array. Every field below is required unless it says optional or names the layers it belongs to. A missing field, a wrongly typed one or a number outside its range makes the document "damaged", and the message names the field's place. Damage that loses only a part (a reference picture, an embedded font, the per-cell data) leaves that part out with a warning instead.

### Document

| Field | Type | Meaning |
|---|---|---|
| `format_version` | int | The format: 6. |
| `app` | string | `"PixelForge"`. Not checked when reading. |
| `width`, `height` | int, 8–1280 | The canvas size in pixels. |
| `pixel_aspect` | float, 0.2–4.0 | Pixel width over height (1.0 square; the C64's multicolour screen 1.87). |
| `preset` | string | The canvas preset the size came from (`"vga_13h"`, `"zx_spectrum"`), or `""`. |
| `target` | object | The retro target the document follows: see [Target](#target). |
| `background_index` | int, 0–255 | The background colour's palette entry. |
| `primary_index`, `secondary_index` | int, 0–255 | The drawing colours' palette entries. |
| `active_palette` | int | The place in `palettes` of the palette in use. |
| `palettes` | list, 1–64 | The document's palettes: see [Palette](#palette). |
| `palette_blend` | object | Blending between palettes over time: see [Palette blend](#palette-blend). |
| `cycle_ranges` | list, 0–8 | The document's colour cycling ranges: see [Cycle range](#cycle-range). |
| `layers` | list, up to 32 | The layers, bottom first: see [Layer](#layer). |
| `fonts` | list, 0–256 | The embedded fonts: see [Font](#font). |

### Palette

| Field | Type | Meaning |
|---|---|---|
| `name` | string | Shown in the palette list. |
| `locked` | bool | A locked palette cannot be edited. |
| `bit_depth` | int: 2, 3, 4, 6 or 8 | Bits per channel the palette keeps to (4 for the Amiga, 6 for the VGA). |
| `colors` | list of strings, 2–256 | The entries, in order, each `"#rrggbb"`. |

### Palette blend

| Field | Type | Meaning |
|---|---|---|
| `enabled` | bool | Whether the palettes blend over time. |
| `stops` | list, 0–16 | Each `{"palette": int, "hold": float, "fade": float}`: the place of a palette in `palettes`, seconds showing it alone (0–600), then seconds fading into the next stop (0–600). After the last stop it fades back to the first. |

### Cycle range

Used in `cycle_ranges` of the document and of each layer.

| Field | Type | Meaning |
|---|---|---|
| `start`, `end` | int, 0–255 | The first and last palette entry of the range (`end` ≥ `start`). |
| `speed` | float, 0.1–60 | Steps per second. |
| `direction` | string | `"FORWARD"`, `"REVERSE"` or `"PING_PONG"`. |
| `mode` | string | `"STEP"` (whole entries) or `"SMOOTH"` (blending between entries). |
| `active` | bool | Whether the range cycles. |

### Layer

| Field | Type | Meaning |
|---|---|---|
| `name` | string | Shown in the layers panel. |
| `kind` | string | `"PIXEL"`, `"TEXT"` or `"REFERENCE"`. |
| `visible` | bool | Shown or hidden. |
| `locked` | bool | A locked layer cannot be painted. |
| `alpha_lock` | bool | Painting only where there are already pixels. |
| `use_document_ranges` | bool | Cycles with the document's ranges (true) or its own (false). |
| `cycling_enabled` | bool | Whether the layer cycles at all. |
| `cycle_ranges` | list, 0–8 | The layer's own ranges. |
| `pixels` | string | The archive entry of its pixels (`"layers/000.rg8"`). |
| `reference_opacity` | float, 0–1 | Reference layers only: how strongly the picture shows. |
| `reference` | string | Reference layers only, optional: the archive entry of its picture (`"references/003.png"`). A damaged picture is left out with a warning. |
| `text` | object | Text layers only, required: see [Text](#text). |

### Text

A Text layer keeps its text and style, so it can be edited again. It also keeps its last drawn pixels like any layer, so it shows right even when its font cannot be loaded.

| Field | Type | Meaning |
|---|---|---|
| `string` | string | The text; `"\n"` starts a new line. |
| `source` | string | `"BUILTIN"` (the pixel font), `"SYSTEM"` (a font installed on the computer) or `"EMBEDDED"` (a font in the file). |
| `font` | string | The font: its name, or for `EMBEDDED` the id of an entry in `fonts`. |
| `size` | int, 4–256 | Size in pixels. |
| `letter_spacing`, `line_spacing` | int, −16–64 | Extra pixels between letters and between lines. |
| `outline` | bool | Whether the text has an outline. |
| `x`, `y` | int | Where the text starts on the canvas (may be off the canvas). |
| `index`, `outline_index` | int, 0–255 | The palette entries of the text and its outline. |

### Font

An embedded font (a TrueType/OpenType file, a BMFont with its pages, or a picture of a grid of characters). Its files are in the archive under `fonts/<id>/`.

| Field | Type | Meaning |
|---|---|---|
| `id` | string | Hex, 1–64 characters: a hash of the font's files and settings, so the same font is embedded once. |
| `name` | string | Shown in the font list. |
| `format` | string | `"TTF"`, `"BMFONT"` or `"GRID"`. |
| `main` | string | The main file's name (the `.ttf`, the `.fnt`, or the grid picture). |
| `files` | list of strings, up to 64 | Every file's name (no folders). |
| `cell_width`, `cell_height` | int, 1–1024 | The size of one character in a `GRID` picture (written for every font). |
| `first_code` | int | The character a `GRID` picture starts at, 32 (space) unless told otherwise (written for every font). |

A font whose files are missing is left out with a warning; its Text layers keep their pixels.

### Target

| Field | Type | Meaning |
|---|---|---|
| `profile`, `mode`, `screen` | string | The ids of the machine, its screen mode and screen size (`"zx_spectrum"`, `"screen"`, `"screen"`; `"c64"`, `"multicolor"`, `"screen"`; `"amiga_ocs"`, `"lowres"`, `"pal"`; `"vga"`, …). All `""` for no target. |
| `cell_width`, `cell_height` | int | The size of the cells the next two fields are kept by; 0 when nothing is kept. |
| `flags` | hex string | One byte per cell, row by row: bit 0 is the ZX Spectrum's FLASH. `""` when nothing is kept. |
| `colors` | hex string | The same number of bytes per cell, row by row: the colours the cell keeps (on the ZX Spectrum, ink then paper), `ff` for none. `""` when nothing is kept. |

Cell data that does not fit the canvas is left out with a warning.

## Pixels

Each `layers/NNN.rg8` holds exactly `width × height × 2` bytes, row by row from the top left, two bytes per pixel:

1. the **palette index** (0–255);
2. the **coverage**: 0 is see-through, 255 is opaque.

These are Godot's `FORMAT_RG8` image bytes. The ZIP compresses them. A file of the wrong size makes the document damaged.

Reference pictures are ordinary PNG files.

## Version history

| Version | PixelForge | Changes |
|---|---|---|
| 1 | M0 | The first format. |
| 2 | M3 | Adds `palette_blend` (palette blending over time). |
| 3 | M4 | Adds `fonts` (embedded fonts) and `text` on Text layers. |
| 4 | M7 | Adds `target` (the retro target's `profile`, `mode` and `screen`). |
| 5 | M7 | Adds per-cell flags to `target` (`flag_width`, `flag_height`, `flags`), for the ZX Spectrum's FLASH. |
| 6 | M7, **0.1.0** | Renames `flag_width` and `flag_height` to `cell_width` and `cell_height`, and adds `colors` (each cell's kept colours, such as ink and paper). |

## Changing the format

Every change to what a `.pforge` file holds, however small, follows this rule (decision D-03):

1. Raise `MigrationChain.LATEST` and describe the new version there and in [Version history](#version-history).
2. Add a step to `MigrationChain.upgrade()` that rewrites an older `document.json` into the new shape, filling new fields with what older files meant.
3. Update this page.
4. Keep every frozen file opening: the files in `tests/data` and their tests stay. A release that brings a new format also freezes a file of it: run `tools/make_format_fixture.gd` (it saves `tests/data/vN_release.pforge` and never replaces one) and add a test that opens it and checks every field, as `test_the_0_1_0_format_opens_with_everything` does.
