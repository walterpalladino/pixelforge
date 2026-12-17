#!/usr/bin/env bash
# Builds PixelForge for Windows, Linux and macOS into build/release: one archive
# each, with the first-run notes from packaging/. Needs Godot's export templates
# (the Build workflow on GitHub installs them; see .github/workflows/build.yml).
# Usage: GODOT_BIN=/path/to/godot tools/build_all.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ -z "${GODOT_BIN:-}" || ! -x "${GODOT_BIN}" ]]; then
	echo "Set GODOT_BIN to the Godot executable." >&2
	exit 2
fi

rm -rf build
mkdir -p build/release
# Keeps Godot from importing what is built.
touch build/.gdignore

# Twice: see run_tests.sh.
"$GODOT_BIN" --headless --path . --quiet --import || true
"$GODOT_BIN" --headless --path . --quiet --import

export_one() {
	local file
	file="$(awk -v name="name=\"$1\"" '$0 == name { found = 1 } found && /^export_path=/ { gsub(/export_path=|"/, ""); print; exit }' export_presets.cfg)"
	mkdir -p "$(dirname "$file")"
	echo "== $1"
	"$GODOT_BIN" --headless --path . --export-release "$1" "$file"
	[[ -s "$file" ]] || { echo "$1 was not built." >&2; exit 1; }
}

for system in Windows Linux macOS; do
	export_one "PixelForge $system"
done

version="$(awk -F'"' '/^config\/version=/ { print $2 }' project.godot)"
stage="build/stage/PixelForge"
pack() {
	rm -rf build/stage
	mkdir -p "$stage"
	cp "packaging/$1/README.txt" "$stage/"
	cp docs/MANUAL.md LICENSE "$stage/"
	case "$1" in
		windows)
			cp build/windows/PixelForge.exe "$stage/"
			(cd build/stage && zip -qry "../release/PixelForge-${version}-windows.zip" PixelForge) ;;
		linux)
			cp build/linux/PixelForge.x86_64 packaging/linux/install.sh packaging/linux/pixelforge.desktop \
				packaging/linux/pixelforge.xml packaging/linux/pixelforge.png "$stage/"
			chmod +x "$stage/PixelForge.x86_64" "$stage/install.sh"
			tar -czf "build/release/PixelForge-${version}-linux-x86_64.tar.gz" -C build/stage PixelForge ;;
		macos)
			unzip -q build/macos/PixelForge.zip -d build/stage/app
			mv build/stage/app/*.app "$stage/PixelForge.app"
			# zip keeps the Unix permissions (the app's executable bit) and, with -y,
			# the bundle's symlinks; Finder restores both.
			(cd build/stage && zip -qry "../release/PixelForge-${version}-macos.zip" PixelForge) ;;
	esac
}
for system in windows linux macos; do
	pack "$system"
done
ls -l build/release
