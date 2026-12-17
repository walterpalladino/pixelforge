#!/usr/bin/env python3
"""Writes PixelForge's application icon (M6-14): an anvil with sparks in a colour
ramp, drawn at 32 x 32 pixels on a dark rounded square.

  icon.svg                              the project icon (one square per pixel)
  assets/icons/app/pixelforge_1024.png  for the Windows (.ico) and macOS (.icns)
                                        exporters, which make every size from it
  packaging/linux/pixelforge.png        256 x 256, for the Linux desktop entry

Run from the project folder: python3 tools/make_app_icon.py
"""

import struct
import zlib
from pathlib import Path

SIZE = 32
COLORS: dict[str, tuple[int, int, int]] = {
    "K": (24, 26, 40),     # background
    "k": (52, 58, 86),     # background rim
    "A": (196, 206, 214),  # anvil, lit
    "a": (118, 132, 150),  # anvil, shade
    "d": (62, 70, 92),     # anvil, base shadow
    "r": (190, 52, 76),    # sparks: the ramp, red to blue
    "o": (240, 120, 72),
    "y": (255, 206, 104),
    "g": (150, 226, 104),
    "c": (72, 172, 236),
    "b": (96, 92, 210),
    "w": (255, 250, 236),  # the hot pixel
}


def draw() -> list[list[str]]:
    grid = [["." for _ in range(SIZE)] for _ in range(SIZE)]
    # Rounded square with a one-pixel rim.
    corner = 4
    for y in range(SIZE):
        for x in range(SIZE):
            dx = max(corner - x, x - (SIZE - 1 - corner), 0)
            dy = max(corner - y, y - (SIZE - 1 - corner), 0)
            distance = (dx * dx + dy * dy) ** 0.5
            if distance <= corner + 0.3:
                grid[y][x] = "k" if distance > corner - 0.8 or x in (0, SIZE - 1) or y in (0, SIZE - 1) else "K"
    # The anvil: (row, first column, last column, colour), lit top, shaded edges.
    spans = [
        (17, 8, 27, "A"),
        (18, 3, 27, "A"), (18, 28, 28, "a"),
        (19, 5, 9, "a"), (19, 10, 26, "A"), (19, 27, 28, "a"),
        (20, 12, 24, "A"), (20, 11, 11, "a"), (20, 25, 25, "a"),
        (21, 14, 22, "A"), (21, 13, 13, "a"), (21, 23, 23, "a"),
        (22, 14, 22, "A"), (22, 13, 13, "a"), (22, 23, 23, "a"),
        (23, 14, 22, "A"), (23, 13, 13, "a"), (23, 23, 23, "a"),
        (24, 12, 24, "A"), (24, 10, 11, "a"), (24, 25, 26, "a"),
        (25, 9, 27, "a"),
        (26, 9, 27, "d"),
    ]
    for row, first, last, color in spans:
        for x in range(first, last + 1):
            grid[row][x] = color
    # Sparks flying up from the strike in a fan, 2 x 2 "pixels" in ramp order,
    # with a few single ones nearer the anvil.
    sparks = [(6, 12, "r"), (8, 8, "o"), (12, 5, "y"), (18, 5, "g"), (22, 8, "c"), (24, 12, "b")]
    for x, y, color in sparks:
        for oy in range(2):
            for ox in range(2):
                grid[y + oy][x + ox] = color
    for x, y, color in [(11, 12, "o"), (13, 10, "y"), (18, 10, "g"), (20, 12, "c")]:
        grid[y][x] = color
    # The hot pixel at the strike point.
    for x, y in [(15, 15), (16, 15), (15, 16), (16, 16)]:
        grid[y][x] = "w"
    return grid


def rgba(grid: list[list[str]], scale: int) -> bytes:
    rows = []
    for y in range(SIZE * scale):
        row = bytearray([0])  # filter: none
        for x in range(SIZE * scale):
            cell = grid[y // scale][x // scale]
            row += bytes(COLORS[cell] + (255,)) if cell in COLORS else bytes(4)
        rows.append(bytes(row))
    return b"".join(rows)


def write_png(path: Path, grid: list[list[str]], scale: int) -> None:
    side = SIZE * scale

    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", side, side, 8, 6, 0, 0, 0)
    data = zlib.compress(rgba(grid, scale), 9)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", data) + chunk(b"IEND", b""))


def write_svg(path: Path, grid: list[list[str]]) -> None:
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 {SIZE} {SIZE}" '
             'shape-rendering="crispEdges">']
    for y, row in enumerate(grid):
        x = 0
        while x < SIZE:
            cell = row[x]
            run = 1
            while x + run < SIZE and row[x + run] == cell:
                run += 1
            if cell in COLORS:
                r, g, b = COLORS[cell]
                parts.append(f'<rect x="{x}" y="{y}" width="{run}" height="1" fill="#{r:02x}{g:02x}{b:02x}"/>')
            x += run
    parts.append("</svg>\n")
    path.write_text("".join(parts))


def main() -> None:
    grid = draw()
    write_svg(Path("icon.svg"), grid)
    write_png(Path("assets/icons/app/pixelforge_1024.png"), grid, 32)
    write_png(Path("packaging/linux/pixelforge.png"), grid, 8)


if __name__ == "__main__":
    main()
