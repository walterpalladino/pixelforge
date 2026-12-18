# Emulator checks

PixelForge's target exports (Retro targets in the manual) are tested byte by byte by the unit tests. Those tests can only check that a file says what PixelForge thinks it says. This document covers the other half: whether the real machine, here an emulator, *shows* what PixelForge shows. Run these checks after changing a target's format, conversion or views, and before a release.

- [Running the checks](#running-the-checks)
- [C64 (automated, VICE)](#c64-automated-vice)
- [C64 in the original programs (by hand)](#c64-in-the-original-programs-by-hand)
- [ZX Spectrum (automated, ZEsarUX)](#zx-spectrum-automated-zesarux)
- [ZX Spectrum by eye](#zx-spectrum-by-eye)
- [Amiga (automated, Amiberry)](#amiga-automated-amiberry)
- [Adding a machine](#adding-a-machine) (VGA M7-26)
- [Results](#results)

## Running the checks

What you need:

- Godot 4.8 (`GODOT_BIN`), as for the unit tests.
- One or more emulators. Each check runs when its emulator is given:
  - **C64:** [VICE](https://vice-emu.sourceforge.io/) 3.x with `x64sc` (`VICE_BIN`). On macOS, use the `bin/x64sc` launcher of the VICE folder, not the `.app`.
  - **ZX Spectrum:** [ZEsarUX](https://github.com/chernandezba/zesarux) (`ZESARUX_BIN`). On macOS, use the binary inside the app: `zesarux.app/Contents/MacOS/zesarux`.
  - **Amiga:** [Amiberry](https://amiberry.com/) (`AMIBERRY_BIN`), with Kickstart 3.1 and the Workbench 3.1 disks. See [the Amiga check](#amiga-automated-amiberry) for what else it needs.

```sh
GODOT_BIN=/path/to/Godot \
VICE_BIN=/path/to/vice/bin/x64sc \
ZESARUX_BIN=/path/to/zesarux.app/Contents/MacOS/zesarux \
tools/run_emulator_checks.sh
```

Both together take about a minute and a half. A VICE window may appear briefly (minimized) for each C64 case; ZEsarUX runs without one.

Set `CHECK_OUT=/some/folder` to keep the files somewhere easy to find. Otherwise they go to the project's `user://` folder, under `c64_vice_check`, `zx_zesarux_check` and `amiga_amiberry_check`.

Each check is stopped if it runs past its time limit, reported as TIMED OUT. The limits are 300 s for the C64, 120 s for the Spectrum and 1200 s for the Amiga. `CHECK_TIMEOUT` (seconds) changes them all.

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

## Adding a machine

The VGA check (M7-26) follows the same steps:

1. **Cases:**
   - a converted many-coloured scene;
   - a pattern that uses every colour in every place the machine has (every plane bit, every palette entry, cycling ranges where the format keeps them);
   - one case per file format.
2. **Show them:**
   - preferably in the machine's own paint program (Deluxe Paint);
   - or in a minimal viewer under an emulator (WinUAE / FS-UAE, DOSBox).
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
