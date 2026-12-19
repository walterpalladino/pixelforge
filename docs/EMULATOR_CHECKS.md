# Emulator checks

PixelForge's target exports (Retro targets in the manual) are tested byte by byte by the unit tests. Those tests can only check that a file says what PixelForge thinks it says. This document covers the other half: whether the real machine, here an emulator, *shows* what PixelForge shows. Run these checks after changing a target's format, conversion or views, and before a release.

- [Running the checks](#running-the-checks)
- [C64 (automated, VICE)](#c64-automated-vice)
- [C64 in the original programs (by hand)](#c64-in-the-original-programs-by-hand)
- [ZX Spectrum (automated, ZEsarUX)](#zx-spectrum-automated-zesarux)
- [ZX Spectrum by eye](#zx-spectrum-by-eye)
- [Amiga (automated, Amiberry)](#amiga-automated-amiberry)
- [PC VGA (automated, DOSBox)](#pc-vga-automated-dosbox)
- [PC VGA in the Deluxe Paint editors (automated)](#pc-vga-in-the-deluxe-paint-editors-automated)
- [Adding a machine](#adding-a-machine)
- [Results](#results)

## Running the checks

What you need:

- Godot 4.8 (`GODOT_BIN`), as for the unit tests.
- One or more emulators. Each check runs when its emulator is given:
  - **C64:** [VICE](https://vice-emu.sourceforge.io/) 3.x with `x64sc` (`VICE_BIN`). On macOS, use the `bin/x64sc` launcher of the VICE folder, not the `.app`.
  - **ZX Spectrum:** [ZEsarUX](https://github.com/chernandezba/zesarux) (`ZESARUX_BIN`). On macOS, use the binary inside the app: `zesarux.app/Contents/MacOS/zesarux`.
  - **Amiga:** [Amiberry](https://amiberry.com/) (`AMIBERRY_BIN`), with Kickstart 3.1 and the Workbench 3.1 disks. See [the Amiga check](#amiga-automated-amiberry) for what else it needs.
  - **PC VGA:** [DOSBox](https://www.dosbox.com/) 0.74 (`DOSBOX_BIN`), with Homebrew's `mingw-w64`; optionally `DPA_PLAY`, Deluxe Paint Animation's installed `PLAY.EXE`, for the Deluxe Paint LBM cases, and `DP2_DIR` / `DPA_DIR`, Deluxe Paint II's and Deluxe Paint Animation's installed folders, for [the editor cases](#pc-vga-in-the-deluxe-paint-editors-automated) (`DPA_DIR` also gives `DPA_PLAY`). See [the VGA check](#pc-vga-automated-dosbox).

```sh
GODOT_BIN=/path/to/Godot \
VICE_BIN=/path/to/vice/bin/x64sc \
ZESARUX_BIN=/path/to/zesarux.app/Contents/MacOS/zesarux \
tools/run_emulator_checks.sh
```

Both together take about a minute and a half. A VICE window may appear briefly (minimized) for each C64 case; ZEsarUX runs without one.

Set `CHECK_OUT=/some/folder` to keep the files somewhere easy to find. Otherwise they go to the project's `user://` folder, under `c64_vice_check`, `zx_zesarux_check`, `amiga_amiberry_check` and `vga_dosbox_check`.

Each check is stopped if it runs past its time limit, reported as TIMED OUT. The limits are 300 s for the C64, 120 s for the Spectrum, 1200 s for the Amiga and 600 s for the PC. `CHECK_TIMEOUT` (seconds) changes them all.

The exit code is 0 when every case matches, 1 when one does not, and 2 when Godot or no emulator is given. Neither emulator's own settings are used or changed: VICE runs with `-default` and a configuration file of its own, ZEsarUX with `--noconfigfile`.

The comparison is shared (`tools/screen_compare.gd`). Each screenshot pixel is taken as the nearest of the machine's palette colours, and it matches when that is the expected entry's colour, so the Spectrum's two blacks count as one.

The display window is expected at a known place in the screenshot. It is only searched for (a few pixels either way, and reported) when most of the picture is wrong there, in case an emulator version crops differently. Searching every time would let a repeating pattern match a shifted window better than a damaged picture matches the right one.

## C64 (automated, VICE)

### What it does

`tools/check_c64_vice.gd` runs six cases:

| Case | Picture | File |
| --- | --- | --- |
| koala_scene | a many-coloured scene converted to Multicolour Bitmap (ordered dithering) | Koala .koa |
| koala_pattern | each 4×8 cell its own three colours (every colour in every place somewhere) and a blue background | Koala .koa |
| art_studio_scene | the scene converted to Hires Bitmap | Art Studio .art |
| art_studio_pattern | each 8×8 cell its own two colours | Art Studio .art |
| sprites_multicolour | 8 multicolour sprites, each with its own colour, white and yellow shared, every bit pair in every row, on blue | SpritePad .spd |
| sprites_hires | 8 hires sprites on light grey | SpritePad .spd |

For each case it:

1. Makes the document and exports it with the format PixelForge offers (File > Export for Target does the same).
2. Wraps the file in a small C64 program (`tools/c64_viewer.gd`): a `SYS 2061` line, about 100 bytes of 6502 code, and the file's bytes at the address the format loads to. The code sets the VIC-II up as the format expects: bitmap or text mode, hires or multicolour, the VIC bank, and where the bitmap and screen RAM are. It then copies screen RAM and colour RAM to where the chip reads them, sets the background and border, and waits. For sprites, the C64 code itself reads each sprite's colour and multicolour flag from the sprite's 64th byte.
3. Runs `x64sc` in a fresh configuration (`-default`, its own `vicerc`, so your VICE settings are neither used nor changed). It uses warp mode, no CRT filter and the `pepto-pal` palette. The program is autostarted, VICE stops after 6,000,000 cycles and saves a screenshot (384×272). VICE ending with "cycle limit reached" (exit code 1) is the normal end.
4. Compares every pixel of the display window (320×200, double-wide pixels doubled; for sprites, the row of sprites and 8 rows under it) with the picture as exported. Each screenshot pixel is taken as the nearest of the 16 C64 colours. The border must show the background colour.

The window is expected at (32, 35) of the screenshot. A few pixels either way are searched, and a different place is reported, in case a VICE version crops differently.

### Reading the result

```
koala_scene            ok: 64000 pixels match
...
sprites_hires          ok: 5568 pixels match
Colours seen: 16 of 16.
VICE's pepto-pal draws every colour seen as PixelForge's C64 (Pepto) palette has it.
All cases match.
```

- The colours report compares the emulator's colours with PixelForge's palette. A difference there is not a failure: emulators disagree on the exact colours, and each pixel still matches its own entry.
- A failing case says how many pixels differ, the first one (`x, y`: the colour the C64 showed instead of the one expected) and any border difference. It also leaves `<case>_diff.png`, with the picture where it matches and red where it does not.
- The output folder keeps, for each case, the exported file (open it in PixelForge or a C64 program), the `.prg` (drag it onto VICE to see it yourself) and `<case>_vice.png` (what VICE showed).
- A wrong place in the result tells you what is wrong:
  - **Whole cells:** screen RAM or colour RAM (nibble order, which slot is which).
  - **Single pixels or bit pairs:** the bitmap order or the pair meanings.
  - **The whole picture shifted:** the window offset.

### Checking the check

A check that cannot fail proves nothing. When changing the check or the viewer, damage each file on purpose and see every case fail where expected. For example, swap the nibbles of one screen RAM byte (`file[8002 + 100]` in a Koala file is cell 100, at x 160, y 16 of the screen), or flip a sprite byte. This was done when the check was written: each case failed in exactly the damaged cell or row.

### What it proves and what it does not

It proves that the C64, reading the bytes at the documented addresses, shows exactly PixelForge's picture. That covers the bitmap order, bit pairs, screen RAM and colour RAM nibbles, the background, sprite layout and attributes, and the palette. It also shows that pepto-pal matches PixelForge's "C64 (Pepto)" colours.

It does not prove that the files load in the original programs. The viewer puts the data where PixelForge's notes say each program puts it, so a wrong idea of a layout would be wrong on both sides. Open questions that only the original programs can settle:

- Art Studio: what the 7 bytes after the screen RAM hold (PixelForge writes the border colour and padding, 9,009 bytes; some sources give 9,002).
- SpritePad: the "SPD" layouts PixelForge reads (V1's count byte, V2-V5 headers), taken from third-party notes.

For those, see the next section.

## C64 in the original programs (by hand)

With the program's disk image (not included with PixelForge or VICE):

1. Put the exported file on a disk image with VICE's `c1541`, under a name the program lists:
   ```sh
   c1541 -format "pixelforge,pf" d64 check.d64 -write koala_scene.koa "pic a sunset"
   ```
   Some programs only list their own file names (Koala Painter's start with a special character). If the file does not appear, save any picture from the program first and copy its name.
2. Start the program in VICE with its disk, attach `check.d64` as drive 9 (or swap disks), and load the picture with the program's own load command.
3. Compare the program's screen with PixelForge's view at 1×, and with `<case>_vice.png`. Then save the picture again from the program, read the saved file back into PixelForge (File > Import Picture), and compare the bytes with the export (`cmp`). Any difference after the picture data (Art Studio's last 7 bytes) answers the open question above.
4. Record the result under [Results](#results).

For SpritePad (a Windows program), open the .spd export directly, and save a file from SpritePad in each of its formats to read back into PixelForge.

## ZX Spectrum (automated, ZEsarUX)

`tools/check_zx_zesarux.gd` runs two cases:

| Case | Picture |
| --- | --- |
| scr_scene | the many-coloured scene converted to the Spectrum (ordered dithering) |
| scr_pattern | every 8×8 cell its own ink and paper, bright in every other band of cells (both blacks appear), every 7th cell flashing |

For each case it:

1. Exports the `.scr` with File > Export for Target's format.
2. Starts ZEsarUX as a 48K with no window (`--vo null`). It records the video to a raw file (`--vofile`, 352×304, 3 bytes a pixel in blue-green-red order) and takes commands over its remote protocol (ZRCP, port 10123).
3. Waits for the 48K to start, sends `load-binary "<file>" 16384 6912` (the screen memory), lets it draw for 2.5 s, then sends `exit-emulator`.
4. Compares the last recorded frame's display window (expected at 48, 56) with the picture as exported. A flashing cell may show either half of its flash, since the frame can catch it in either phase. The border is not checked: a `.scr` file has none.

It keeps `<case>.scr`, `<case>_zesarux.png` (the frame compared) and, when a case fails, `<case>_diff.png`.

ZEsarUX 12.1's `save-screen` command writes an all-black BMP here, with or without a window. That is why the check records the video instead.

The check's own check was also run. Swapping one cell's ink and paper in the file and flipping one bitmap byte made each case fail by exactly those 72 pixels (64 + 8), in the right places.

What this proves: the bitmap's thirds and line order, the attribute bits (ink, paper, BRIGHT, FLASH), and both blacks, as a 48K shows them. Unlike the C64 viewer, nothing of PixelForge's runs in the emulator: ZEsarUX reads the file bytes straight into screen memory.

## ZX Spectrum by eye

FLASH *timing* (16 frames each way) is not compared. Check it once by eye: open `scr_pattern.scr` in an emulator with a window (Fuse, or ZEsarUX's Smart Load), and set PixelForge's view of the same document beside it with colour cycling on. The same cells should swap at the same rate, 0.32 s each way.

## Amiga (automated, Amiberry)

### What it does

`tools/check_amiga_amiberry.gd` exports one case per Amiga mode. Each case is shown by the Amiga's own ILBM reader and compared pixel by pixel. The reader is MultiView on Workbench 3.1, which reads the file through `ilbm.datatype`: BMHD, CMAP, CAMG and BODY. No PixelForge code runs on the Amiga.

| Case | Mode, screen | Machine | Picture |
| --- | --- | --- | --- |
| lowres_scene | LowRes, PAL | A500 (OCS) | a scene drawn in the start palette |
| lowres_laced_pattern | LowRes Interlaced, NTSC | A500 (OCS) | every entry in every column and line |
| hires_pattern | HiRes, PAL | A500 (OCS) | every entry in every column and line |
| hires_laced_scene | HiRes Interlaced, NTSC | A500 (OCS) | scene |
| ehb_pattern | Extra Half-Brite, PAL | A500 (OCS) | all 64 entries, the 32 half-bright ones included |
| ehb_laced_scene | Extra Half-Brite Interlaced, NTSC | A500 (OCS) | scene |
| ham_scene | HAM, PAL | A500 (OCS) | a scene converted to HAM |
| ham_laced_pattern | HAM Interlaced, NTSC | A500 (OCS) | random entries mended by Fix Clashes (many single-channel changes) |
| superhires_pattern | Super-HiRes, PAL | A500+ (ECS) | single-pixel diagonals of the 4 colours |
| superhires_laced_scene | Super-HiRes Interlaced, NTSC | A500+ (ECS) | scene |

**Machines.** Each mode runs on a machine that has it. The OCS modes run on an A500 with the original chip set, the ECS modes on an A500+. Both use Kickstart 3.1, because MultiView and the datatypes need AmigaOS 3.0 or later. The A500+'s own Kickstart 2.04 has no ILBM reader. Kickstart 3.1 on these machines was a common upgrade, and the chips decide which modes can be shown.

For each case it:

1. Makes the document and exports it with File > Export for Target's format.
2. Boots Amiberry from a folder unpacked from the Workbench 3.1 disk (once, with `tools/adf_extract.py`). The folder's own startup-sequence:
   - sets up the assigns;
   - loads the PAL and NTSC monitor drivers from the Storage disk, so NTSC screens open on a PAL machine;
   - runs IPrefs with pointer preferences whose image is clear, so the mouse pointer is invisible and covers nothing;
   - runs `MultiView SYS:case.iff SCREEN BACKDROP`, which shows the picture on a screen of the file's own display mode, with no title bar or borders.
3. Captures Amiberry's window with macOS `screencapture`, at 14 s and then every few seconds until a capture matches (up to 44 s). Amiberry has no screenshot command. The window is found by Amiberry's process with `tools/amiga_window.swift`, built once with `swiftc`. Captures come tagged with the display's colour space (Display P3) and are converted back to sRGB with `sips`.
4. Finds the picture in the capture: the area that is not the border colour. From that it gets the scale (whole capture pixels per Amiga pixel) and the offset that matches best. Then it compares the centre of every Amiga pixel with the export's colour, within 24 per channel.

Amiberry settings that matter, all set by the check:
- **`--model` before `-r`:** the model is a preset that otherwise puts its own Kickstart back.
- **Nearest-neighbour scaling:** without it the pixels are smoothed.
- **Interlaced modes, `gfx_linemode=double2` (double, frames):** both fields are woven. By default Amiberry shows one field with its lines doubled, so every other line of an interlaced picture is never seen.
- **ECS modes, Super-HiRes output (`gfx_resolution=superhires`, a 1440-wide window):** otherwise pairs of Super-HiRes pixels are merged.

### Running it

What it needs:
- **Amiberry** (`AMIBERRY_BIN`): the binary inside the app, `Amiberry.app/Contents/MacOS/Amiberry`. Tested with 5.6.1.
- **Kickstart 3.1** (`AMIGA_KICKSTART`): version 40.63, A500/A600/A2000. Some TOSEC "40.63" files are relocated dumps that show a green screen; use a ROM whose first bytes are `11 14 4E F9 00 F8 00 D2`.
- **The Workbench 3.1 Workbench and Storage disks** (`AMIGA_WORKBENCH`, `AMIGA_STORAGE`, `.adf`).
- **python3, and swiftc** from Xcode's command line tools.
- **The Screen Recording permission** for the app that runs the check, such as VS Code or Terminal. No input permission is needed: nothing is typed or clicked.

```sh
GODOT_BIN=/path/to/Godot \
AMIBERRY_BIN=/path/to/Amiberry.app/Contents/MacOS/Amiberry \
AMIGA_KICKSTART=/path/to/kick31.rom \
AMIGA_WORKBENCH=/path/to/amiga-os-310-workbench.adf \
AMIGA_STORAGE=/path/to/amiga-os-310-storage.adf \
tools/run_emulator_checks.sh
```

- **Time and windows:** the ten cases take about three and a half minutes. Each opens an Amiberry window for about 30 s; leave it on screen and don't cover it with a full-screen app.
- **Choosing cases:** `AMIGA_CASES=ham_scene,ehb_pattern` runs only those.
- **Files kept:** the output folder (`CHECK_OUT`, or `user://amiga_amiberry_check`) keeps, for each case:
  - the `.iff`;
  - `<case>_amiberry.png`, the capture compared, with the title bar removed;
  - `<case>_diff.png` when it fails.
  - It also keeps the unpacked boot folder: drop any ILBM in as `boot/case.iff` to see it on the Amiga yourself.

### Checking the check

`AMIGA_DAMAGE=1` changes colour entry 1's red in the CMAP of the file the Amiga reads, and prints how many pixels use entry 1. This was done when the check was written, and every case failed by exactly the damaged pixels:

- **HiRes pattern:** 10,240 pixels, every pixel of entry 1.
- **HAM scene:** 2,161 pixels.
- **Super-HiRes Interlaced scene:** 95,168 pixels.
- **Extra Half-Brite pattern:** 2,560, entry 1 and also entry 33, the half-bright copy the chips make from entry 1.
- **LowRes scene:** passed, since it never uses entry 1.

### What it proves and what it does not

**It proves** that the Amiga's own ILBM reader shows each export, in its own display mode, exactly as PixelForge shows it. That covers:
- **The file:** bitplanes and their order, ByteRun1 compression, the colour registers at 4 bits per channel, CAMG (LowRes, HiRes, Interlaced, Extra Half-Brite, HAM, Super-HiRes, and PAL or NTSC).
- **What the chips make:** HAM codes, and Extra Half-Brite's half-bright colours.
- **NTSC heights.**

**It does not prove** that Deluxe Paint opens the files. Driving Deluxe Paint needs mouse clicks in its requesters, which would need input control of the Mac. On macOS 27 that comes only with "System & App Protection Override", which grants full control of the computer and is not worth it here. Deluxe Paint III can also not open HAM or Super-HiRes pictures. Opening the exports in Deluxe Paint by hand is left as a check of its own.

**Not covered:** colour cycling ranges (CRNG) are kept in the files, but MultiView doesn't cycle them.

## PC VGA (automated, DOSBox)

### What it does

`tools/check_vga_dosbox.gd` exports a **raw screen dump** and its **.pal** (File > Export for Target, PC VGA) for every VGA mode. An emulated PC shows each one and the check compares it pixel by pixel.

The program that shows them is `VGAVIEW.COM`, built by the check from `tools/vga_view.s`, about 400 bytes. It does what the dump's layout says a program does:
- sets the mode: 13h and 12h through the BIOS, the tweaked modes through the VGA's registers, as in Abrash's *Graphics Programming Black Book*;
- writes the 768 bytes of the .pal to the DAC;
- copies the dump into video memory: in one go for 13h, a plane at a time through the sequencer's map mask for the others.

No PixelForge code runs in DOS. DOSBox runs as a plain VGA card (`machine=vgaonly`).

| Case | Mode | Picture |
| --- | --- | --- |
| 13h_bands | 13h | pure red, green, blue and grey bands, each with all 64 DAC levels; prints what each level shows as |
| 13h_scene | 13h | a scene in the BIOS's default palette |
| 13h_pattern | 13h | every entry in every column and line, in a palette of 256 distinct colours |
| mode_x_scene, mode_x_pattern | Mode X, 320×240 | scene, pattern |
| tweaked_400_pattern | 320×400 | pattern |
| tweaked_360_scene, tweaked_360_pattern | 360×480 | scene, pattern |
| 12h_scene, 12h_pattern | 12h, 640×480 × 16 | scene in the EGA colours, pattern; the 16 colours sit in the DAC registers the BIOS points them at |

For each case it:
1. Exports the dump and .pal and copies them to the DOS drive (a folder) as `CASE.RAW` and `CASE.PAL`.
2. Starts DOSBox with a configuration of its own: no scaler, no aspect correction, OpenGL output, and `VGAVIEW <mode>` in the autoexec. DOSBox's own settings are not read or changed.
3. Captures DOSBox's window with `screencapture` (found by process with `tools/amiga_window.swift`) at 4 s, then every few seconds up to 16 s, until a capture matches.
4. Removes the title bar. The picture fills the window, so the scale (whole capture pixels per VGA pixel) is the window's size over the mode's. It then compares the centre of every VGA pixel with the export's colour, within 24 per channel. Pixels under the window's rounded bottom corners (32 capture pixels) are not compared, and are counted in the result.

DOSBox settings that matter, all set by the check:
- **`output=opengl`:** the `surface` output on recent macOS draws each colour as (green, red, 0), so every colour is wrong. The pure colour bands showed it.
- **No colour conversion of the capture:** OpenGL output is not colour-managed, so the capture holds the DAC's colours as they are. Converting from Display P3 to sRGB, as the Amiga check does, moves saturated colours.
- **What DOSBox shows:** each 6-bit value shifted left 2, with red and blue at 5 bits (white is F8 FC F8). So in DOSBox's window, red and blue levels 2k and 2k + 1 can't be told apart; the tolerance covers it.

### Running it

What it needs:
- **DOSBox** (`DOSBOX_BIN`): the binary inside the app, `dosbox.app/Contents/MacOS/DOSBox`. Tested with 0.74-3-3, the x86-64 build, under Rosetta.
- **mingw-w64** (`brew install mingw-w64`): its i686 assembler and objcopy build the viewer. No DOS toolchain is needed.
- **swiftc** from Xcode's command line tools, and **the Screen Recording permission**, as for the Amiga. Nothing is typed or clicked.

```sh
GODOT_BIN=/path/to/Godot \
DOSBOX_BIN=/path/to/dosbox.app/Contents/MacOS/DOSBox \
tools/run_emulator_checks.sh
```

- **Time and windows:** the ten cases take about two and a half minutes, each with a DOSBox window open for about 15 s. Leave it on screen.
- **Choosing cases:** `VGA_CASES=12h_scene,mode_x_pattern` runs only those.
- **Files kept:** the output folder keeps, for each case:
  - the `.raw`, `.pal` and `.conf`;
  - `<case>_dosbox.png`, the capture compared;
  - `<case>_diff.png` when it fails.
  - The `drive` folder is the DOS drive, with `VGAVIEW.COM`: put any dump there as `CASE.RAW` and `CASE.PAL` and run `VGAVIEW 1` (or `x`, `4`, `6`, `2`) in DOSBox to see it yourself.

### Checking the check

`VGA_DAMAGE=1` changes entry 1's red in the .pal the PC reads by 32 of 63 levels. In 12h that is DAC register 1, which the BIOS points entry 1 at. This was done when the check was written, and every case failed by exactly the pixels using entry 1:

| Case | Pixels that failed |
| --- | --- |
| 13h_pattern | 245 |
| mode_x_pattern | 293 |
| tweaked_360_pattern | 668 |
| 12h_pattern | 19,168 (the 19,200 that use entry 1, less those under the window's corners) |

For the Deluxe Paint LBM cases it changes entry 1's red in the LBM's `CMAP` by 0x80 (the same 32 levels). Done 2026-12-19: 13h_pattern_pbm failed by the 245 pixels using entry 1, and 13h_cycle_ilbm too (no offset of the range matched). 13h_scene_ilbm still matched, since the scene uses no entry 1, as with the raw 13h_scene.

### Deluxe Paint LBM cases (PLAY)

With `DPA_PLAY` set to Deluxe Paint Animation's installed `PLAY.EXE` ([installing it](#deluxe-paint-animation-installing-it-and-its-player)), the check also exports Mode 13h pictures as **Deluxe Paint LBM** (PBM, M7-25) and **Deluxe Paint II ILBM** (planar, M7-27), and shows them with Deluxe Paint's own player: `PLAY -dt 600 CASE.LBM` at `cycles=fixed 10000`. Without `DPA_PLAY` these cases are skipped.
- **13h_scene_pbm, 13h_pattern_pbm, 13h_scene_ilbm, 13h_pattern_ilbm:** no cycling; compared pixel for pixel as above.
- **13h_cycle_pbm, 13h_cycle_ilbm:** the pattern with one Forward range, entries 32-63 at 4 steps a second. Two captures 2 seconds apart must each match the picture exactly at some offset of the range. The offsets must show it moved in PixelForge's direction (colours up the range) at about its speed (within 35%, at least 2 steps).
- **Not Mode 12h:** PLAY works only in 320×200, so a 640×480 picture would show only its top-left corner. Mode 12h's ILBM is left to Deluxe Paint II.

### What it proves and what it does not

**It proves:**
- **The dump layout** of every mode is what a DOS program copying it into video memory needs:
  - 13h linear;
  - Mode X, 320×400 and 360×480 unchained, a plane per x mod 4;
  - 12h as four bitplanes.
- **The .pal** loads into the DAC as it is, 12h included.
- **The colours** come out as PixelForge's 6-bit palette.
- **The tweaked modes' sizes** are right on an emulated VGA: 320×240, 320×400 and 360×480 each fill the screen.
- **Mode 13h's PBM and planar ILBM** load in Deluxe Paint's own code (its player) with the right pixels and colours, and their cycle ranges turn in PixelForge's direction at PixelForge's speed.

- **With the editor cases,** that Deluxe Paint II (13h and 12h ILBM) and Deluxe Paint Animation (13h PBM) load the exports in their editors, cycle them the same way, and save files PixelForge opens back the same ([the editor cases](#pc-vga-in-the-deluxe-paint-editors-automated)).

**It does not prove:**
- **PCX in Mode 12h** (the 16-colour planar kind). Only the 256-colour PCX is opened in an editor (Deluxe Paint II cannot read PCX, and Deluxe Paint Animation works only in 320×200); the 12h one is left to the unit tests' byte checks.
- **Real hardware timing.** DOSBox's VGA is an emulation, so a real monitor's sync for the tweaked modes isn't checked.

## Deluxe Paint Animation: installing it and its player

**Installing needs no hands** (done 2026-12-19, kept outside the repository in `~/DOSBox/DPA`):
1. Unpack all four disk images into one folder (`7z x -o<folder> <image>` for each). The disks have no volume labels; each is told apart by its folder (DA1 to DA4), so with all four in one folder the installer never asks for a disk change.
2. Put KEYFEED.COM in that folder. It is built from `tools/key_feed.s` like VGAVIEW. It stays resident and, every 2 seconds, puts the next key of its script into the BIOS keyboard buffer when that buffer is empty (`#` is Enter).
3. In DOSBox: `mount a <folder> -t floppy`, `mount c <target>`, `a:`, `KEYFEED C##`, `INSTALL`. The keys answer "which hard disk drive? C" and accept the default directory `DA`. About 30 seconds later it reports "Installation Complete!" with all 90 files.

**PLAY.EXE** (the "DeluxePaint Animation Player Utility") shows pictures and animations from the command line: `PLAY -dt 30 PICTURE.LBM`.
- **It needs a fixed CPU speed.** With `cycles=max` it shows only black, even its own demo; `cycles=fixed 10000` works.
- **Write the `.LBM` extension.** Without one it looks for `.ANM`.
- **`-dt <seconds>` keeps a picture up.** `-wait` waits for a key *before* showing, so the screen stays black.
- **It cycles colours** as Deluxe Paint does (`-co` turns cycling off).
- **It shows PixelForge's 13h PBM and 13h planar ILBM** (M7-27), both cycling: compared pixel for pixel by the [LBM cases](#deluxe-paint-lbm-cases-play).
- **It works only in 320×200.** A 640×480 Mode 12h ILBM shows only its top-left 320×200 corner, so Mode 12h still needs Deluxe Paint II. Its 640×400 sample TOWN.LBM needs an SVGA card.
- **Its own PBMs** have full 8-bit colour maps (white 255) and 0 where PixelForge writes the 8-bit colour-map flag. TUT256.LBM has 16 `CRNG` chunks.

## PC VGA in the Deluxe Paint editors (automated)

The same check (`tools/check_vga_dosbox.gd`, M7-28) also loads the exports in the Deluxe Paint editors themselves, when their installed folders are given: `DP2_DIR` for Deluxe Paint II, `DPA_DIR` for Deluxe Paint Animation (the disk images and installs stay outside the repository). Without them these cases are skipped.

```sh
DP2_DIR=~/DOSBox/DP2 DPA_DIR=~/DOSBox/DPA DOSBOX_BIN=... GODOT_BIN=... tools/run_emulator_checks.sh
```

**Cases:** the pattern, exported as each editor reads it, with one Forward range where the format keeps one.
- **dp2_13h_ilbm:** Deluxe Paint II ILBM in Mode 13h, range 32-63 at 4 steps a second; `DP F`.
- **dp2_12h_ilbm:** Deluxe Paint II ILBM in Mode 12h, range 2-15 at 2 steps a second; `DP K`. Mode 12h is checked nowhere else in an emulator. (A range of 8 at 4 a second turns once in exactly the 2 seconds between captures, so the captures could not see it move.)
- **dpa_13h_pbm:** Deluxe Paint LBM (PBM) in Mode 13h, range 32-63 at 4 steps a second; `DA`.
- **dpa_13h_pcx:** PC Paintbrush PCX in Mode 13h, no range (PCX keeps none); `DA`. The load requester is first switched to PCX by a click on its radio button, and the save keeps that: BACK.PCX. No Tab: Deluxe Paint Animation's own default ranges would turn a picture that has none. PixelForge opens a PCX without a target (any PC program makes them), so the read-back compares the indices and the colours >> 2, not the mode.

**How the editors are driven.** DOSBox 0.74 has no input scripting, and input from the Mac would need control of the whole computer. So the drive gets **MOUSEKEY.COM**, built from `tools/mouse_key.s` like VGAVIEW. It stays resident and replays `MSCRIPT.BIN`, which the check writes (`MouseScript`):
- **The mouse:** it answers the Microsoft mouse driver's calls (INT 33h: position, buttons, press and release counts, motion) from the script. It calls the program's event handler (functions 0Ch, 14h) on each scripted move or click. Deluxe Paint II and Animation are driven by that handler: they never ask for the position. Each move is passed to DOSBox's own driver too, so its pointer follows. Coordinates are the driver's: 8 to a pixel in both modes.
- **The keys:** they go into the BIOS keyboard buffer as KEYFEED's do.

**The session**, the same in each editor, at times with room for their lag (`cycles=fixed 30000`; slower and they fall behind the script):
1. `l` opens Load Picture; Enter loads the first entry. The drive holds only the program's files (not its pictures) and CASE.LBM, so that entry is the case.
2. F10 hides the menus and toolbox; the pointer is parked at pixel (1, 1).
3. A capture with cycling off must match the picture exactly. Pixels under the pointer (the top-left 12×12) and the window's corners are not compared.
4. Tab starts cycling. Two captures 2 seconds apart are judged as for the [PLAY cases](#deluxe-paint-lbm-cases-play): each exact at some offset, moved PixelForge's way at its speed. Tab stops it, F10 brings the menus back.
5. It saves as BACK.LBM. Deluxe Paint II's Save is in its File menu: pressed on the title, dragged to the item, released. Deluxe Paint Animation's is Shift+S. Then `back` and Enter in the file name. The UI is drawn in the picture's colours, so it may not be visible; the gestures do not need it.
6. PixelForge opens BACK.LBM. It must open in the same mode, with every pixel's index, every colour and the range (bounds, direction, speed within 0.1).

**What the editors write:**
- **Deluxe Paint II** writes the same colours. In 13h some 8-bit values differ (21 where PixelForge writes 20, both level 5); in 12h they are identical. It adds a DPPV chunk and writes rate 2730 where PixelForge writes 2731.
- **Deluxe Paint Animation** writes each 6-bit level v as `v × 4 + 3` (23 for 5, 171 for 42) in its LBMs. It adds 3 inactive ranges, padding CRNGs, and DPPS and TINY chunks. Its PCX palette is byte for byte what PixelForge wrote.
- **PixelForge reads VGA pictures as the DAC takes them** (`VgaProfile.file_colors()`): each 8-bit value >> 2, as Deluxe Paint loads them. Rounding to the nearest level would read Deluxe Paint Animation's 23 as level 6, not 5: 145 of the pattern's 256 colours came back one level up before this was changed (M7-28). Pictures without a target keep their 8-bit colours.

**Checking the check:** `VGA_DAMAGE=1` changes entry 1's red in CASE.LBM, so the capture with cycling off must fail. For a PCX it changes entry 1's red in the 768-byte palette at the file's end. Done 2026-12-19: all four failed by the pixels of entry 1 outside the pointer's corner (244 of 245 in 13h, 19,160 of 19,200 in 12h).

**The editors**, as found (the disk images are not in the repository):
- **Deluxe Paint II v1.0** (1988, one 720K disk).
  - **It runs in DOSBox straight from the disk's files.** `dp f` starts it in MCGA 320×200 × 256 with no menu, and `dp k` in VGA 640×480 × 16. It asks for a Microsoft-compatible mouse driver.
  - **It saves planar ILBM.** Its 24 sample pictures and brushes are planar ILBM, including the 256-colour ones (8 planes). Their colour maps are full 8-bit values (white 255), not 6-bit × 4. PixelForge reads all 24: 2 to 256 colours, the cycle ranges, aspect 5:6. PixelForge opens MOVIN.LBM and PROFITS.LBM as Mode 13h and BLUPRINT.LBM as Mode 12h; its 16-colour 320×200 samples open without a target.
  - **It most likely cannot open PBM.** PBM came with Deluxe Paint IIe (1989).
  - **It ignores a picture named on the command line;** loading takes the requester.
- **Deluxe Paint Animation** (1990, four 360K disks). It works in 320×200 × 256, reads and writes PBM, and reads and writes PCX too (Load Picture's PCX button). Its files are packed in `.EA` archives that its `INSTALL.EXE` unpacks ([installed without hands](#deluxe-paint-animation-installing-it-and-its-player)). It needs its MONOFONT and CLRFONT folders next to DA.EXE ("MONOFONT\SYSTEM.M8 is missing" otherwise). Its Pict menu has Load (`l`) and Save (Shift+S).

## Adding a machine

The checks above follow the same steps:

1. **Cases:**
   - a converted many-coloured scene;
   - a pattern that uses every colour in every place the machine has (every plane bit, every palette entry, cycling ranges where the format keeps them);
   - one case per file format.
2. **Show them:**
   - preferably in the machine's own paint program (Deluxe Paint);
   - or in a minimal viewer under an emulator (MultiView on the Amiga, VGAVIEW in DOSBox).
   - Automate it when the emulator can run from the command line and save a screenshot (VICE: `-limitcycles` and `-exitscreenshot`; DOSBox: a batch file and its screenshot key, or a capture of the window).
3. **Compare:** pixel by pixel with PixelForge's picture as exported, each screenshot pixel taken as the nearest palette colour. Report the first difference and leave a picture of the differences.
4. **Check the check:** damage the file on purpose and see the case fail.
5. **Record:** add the result here and to the milestone in TODO.md.

## Results

| Date | Machine | Emulator | Result |
| --- | --- | --- | --- |
| 2026-12-17 | C64 (Koala, Art Studio, SpritePad, multicolour and hires sprites) | VICE 3.7.1 x64sc (arm64, GTK3, macOS), pepto-pal | All 6 cases match pixel for pixel; borders right; all 16 colours identical to PixelForge's "C64 (Pepto)". Damaged files fail where expected. Not yet checked in the original programs. |
| 2026-12-17 | ZX Spectrum (.scr: scene, pattern with BRIGHT, both blacks, FLASH) | ZEsarUX 12.1 (macOS), 48K | Both cases match pixel for pixel. ZEsarUX draws normal colours at C0 where PixelForge's "ZX Spectrum" palette has D7 (bright ones agree); each still matches its own entry. Damaged files fail by exactly the damaged pixels. FLASH timing not yet checked by eye. |
| 2026-12-18 | Amiga OCS and ECS (ILBM: LowRes, HiRes, Interlaced, Extra Half-Brite, HAM, Super-HiRes; PAL and NTSC) | Amiberry 5.6.1 (arm64, macOS), A500 OCS and A500+ ECS, Kickstart 3.1, Workbench 3.1 MultiView | All 10 cases match pixel for pixel (1,889,280 pixels). Damaged colour maps fail by exactly the damaged pixels (Extra Half-Brite also by the half-bright copies the chips make). Not opened in Deluxe Paint: driving it needs input control of the Mac, and Deluxe Paint III has no HAM or Super-HiRes. |
| 2026-12-18 | PC VGA (raw dumps and .pal: 13h, Mode X, 320×400, 360×480, 12h) | DOSBox 0.74-3-3 (x86-64 under Rosetta, macOS), machine=vgaonly, OpenGL output; VGAVIEW.COM | All 10 cases match pixel for pixel: 1,431,168 of 1,433,600 compared, the 2,432 under the window's rounded corners left out. Pure colour bands: every channel's 64 levels as v × 4 (red and blue at 5 bits in DOSBox's window). Damaged palettes fail by exactly the pixels of entry 1. LBM and PCX not yet opened in Deluxe Paint. |
| 2026-12-19 | PC VGA, Mode 13h Deluxe Paint LBM (PBM) and Deluxe Paint II ILBM (planar), with and without cycling | DOSBox 0.74-3-3 as above, `cycles=fixed 10000`; Deluxe Paint Animation's PLAY.EXE (1990) | All 6 cases match pixel for pixel (63,872 of 64,000 compared each, 128 under the corners). Cycling: both captures exact at an offset of the range; 8 or 9 steps in 2.00 s at 4 a second, in PixelForge's direction, PBM and ILBM alike. Damaged colour maps fail by exactly the pixels of entry 1. Run with the 10 raw cases: all 16 match. Mode 12h ILBM and the Deluxe Paint editors still by hand. |
| 2026-12-19 | PC VGA in the Deluxe Paint editors: Deluxe Paint II ILBM in 13h and 12h, Deluxe Paint LBM (PBM) in 13h, cycling, saved back | DOSBox 0.74-3-3 as above, `cycles=fixed 30000`; Deluxe Paint II v1.0 (1988) and Deluxe Paint Animation (1990), driven by MOUSEKEY.COM | All 3 cases: loaded and shown exactly (63,728 of 64,000 and 306,544 of 307,200 compared, the rest under the pointer and the window's corners); cycling exact at both captures, 8 steps in 2 s at 4 a second (12h: 4 at 2), PixelForge's direction; each editor's save opens in PixelForge in the same mode with the same pixels, colours and range. Deluxe Paint Animation writes levels as v × 4 + 3: PixelForge now reads VGA colours >> 2 (145 colours were one level up before). Damaged colour maps fail by the pixels of entry 1. Run with the 16 other cases: all 19 match. |
| 2026-12-19 | PC VGA, Mode 13h PCX in Deluxe Paint Animation's editor, saved back | as above | Loaded and shown exactly (63,728 compared); its save, BACK.PCX, has the same indices and the same palette bytes. A damaged palette fails by the pixels of entry 1. |
