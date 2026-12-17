#!/bin/sh
# Installs PixelForge for the current user: the program in ~/.local/bin, a menu
# entry, the icon, and .pforge files opening with it. Run it beside PixelForge.x86_64.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
bin="$HOME/.local/bin"
share="${XDG_DATA_HOME:-$HOME/.local/share}"
mkdir -p "$bin" "$share/applications" "$share/mime/packages" "$share/icons/hicolor/256x256/apps"
install -m 755 "$here/PixelForge.x86_64" "$bin/pixelforge"
install -m 644 "$here/pixelforge.desktop" "$share/applications/"
install -m 644 "$here/pixelforge.xml" "$share/mime/packages/"
install -m 644 "$here/pixelforge.png" "$share/icons/hicolor/256x256/apps/pixelforge.png"
update-mime-database "$share/mime" 2>/dev/null || true
update-desktop-database "$share/applications" 2>/dev/null || true
echo "Installed. Make sure $bin is in your PATH."
