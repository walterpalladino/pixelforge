PixelForge for Linux (x86_64)
=============================

Run it from this folder:

    ./PixelForge.x86_64

If it does not start, make it executable first:

    chmod +x PixelForge.x86_64

To add it to the applications menu, with its icon, and have .pforge files open
with it, run:

    ./install.sh

This puts the program in ~/.local/bin (as "pixelforge") and the menu entry in
~/.local/share/applications. To remove it, delete ~/.local/bin/pixelforge,
~/.local/share/applications/pixelforge.desktop,
~/.local/share/mime/packages/pixelforge.xml and
~/.local/share/icons/hicolor/256x256/apps/pixelforge.png.

PixelForge keeps its settings, recent files and autosaves in
~/.local/share/godot/app_userdata/PixelForge.
