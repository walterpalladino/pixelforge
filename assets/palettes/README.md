# Built-in palettes

One colour per line, `rrggbb` (the Lospec `.hex` format). The list of palettes, their
names, bit depths and lock state is in `core/io/builtin_palettes.gd`.

| File | Colours | Source |
|---|---|---|
| `game_boy.hex` | 4 | The common DMG green shades (Lospec "Nintendo Gameboy (BGB)"). |
| `cga_mode4_palette1_high.hex` | 4 | IBM CGA mode 4, palette 1, high intensity: black, light cyan, light magenta, white. |
| `cga_mode4_palette0_high.hex` | 4 | IBM CGA mode 4, palette 0, high intensity: black, light green, light red, yellow. |
| `zx_spectrum.hex` | 16 | ZX Spectrum ULA: index bits G R B; normal intensity 0xD7, bright 0xFF. Black is the same in both halves. |
| `c64_pepto.hex` | 16 | Commodore 64, Philip "Pepto" Timmermann's measured palette (2001). |
| `c64_colodore.hex` | 16 | Commodore 64, Colodore palette (Pepto, 2017 revision). |
| `ega.hex` | 16 | IBM EGA/VGA default text palette (CGA colours with brown at 6). |
| `pico8.hex` | 16 | PICO-8, from lospec.com/palette-list/pico-8. |
| `db16.hex` | 16 | DawnBringer 16, from lospec.com/palette-list/dawnbringer-16. |
| `db32.hex` | 32 | DawnBringer 32, from lospec.com/palette-list/dawnbringer-32. |
| `amstrad_cpc.hex` | 27 | Amstrad CPC firmware colours: index = 9·G + 3·R + B, levels 0x00, 0x80, 0xFF. |
| `nes.hex` | 55 | NES 2C02, from lospec.com/palette-list/nintendo-entertainment-system. The list has 55 entries: it keeps two near-identical whites (`fcfcfc` and `f8f8f8`). |
| `vga_mode13h.hex` | 256 | IBM VGA default mode 13h palette, from the BIOS 6-bit DAC values widened with round(v·255/63): 0-15 EGA colours, 16-31 greys, 32-247 nine blocks of 24 hues (high, medium and low intensity, each at high, medium and low saturation), 248-255 black. |
