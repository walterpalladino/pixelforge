#!/usr/bin/env bash
# Runs the emulator checks (M7-14, docs/EMULATOR_CHECKS.md): PixelForge's
# exports shown by emulators and compared pixel for pixel. Each check runs when
# its emulator is given; at least one must be.
#   VICE_BIN     VICE's x64sc (C64)            .../vice/bin/x64sc
#   ZESARUX_BIN  ZEsarUX's binary (ZX Spectrum) .../zesarux.app/Contents/MacOS/zesarux
#   AMIBERRY_BIN Amiberry's binary (Amiga)     .../Amiberry.app/Contents/MacOS/Amiberry
#                with AMIGA_KICKSTART (Kickstart 3.1), AMIGA_WORKBENCH and
#                AMIGA_STORAGE (the Workbench 3.1 Workbench and Storage disks)
#   DOSBOX_BIN   DOSBox's binary (PC VGA)      .../dosbox.app/Contents/MacOS/DOSBox
#                (needs Homebrew's mingw-w64 to build the DOS viewer)
#                with DPA_PLAY (Deluxe Paint Animation's PLAY.EXE, installed)
#                also the Deluxe Paint LBM cases; without it they are skipped
#                with DP2_DIR and DPA_DIR (Deluxe Paint II's and Deluxe Paint
#                Animation's installed folders) also the editor cases (M7-28);
#                DPA_DIR alone also gives DPA_PLAY
# A VICE window may open briefly (minimized) for each C64 case; ZEsarUX runs
# without one; Amiberry and DOSBox open a window for each case (it is captured,
# so leave it on screen).
# Each check is stopped if it runs past its time limit (CHECK_TIMEOUT seconds
# changes them all).
# Usage: GODOT_BIN=/path/to/godot VICE_BIN=... ZESARUX_BIN=... tools/run_emulator_checks.sh
# CHECK_OUT=/folder keeps the files, programs and screenshots somewhere else
# (default: the project's user:// folder).
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ -z "${GODOT_BIN:-}" || ! -x "${GODOT_BIN}" ]]; then
	echo "Set GODOT_BIN to the Godot executable." >&2
	exit 2
fi

checks=()
if [[ -n "${VICE_BIN:-}" ]]; then checks+=(check_c64_vice); fi
if [[ -n "${ZESARUX_BIN:-}" ]]; then checks+=(check_zx_zesarux); fi
if [[ -n "${AMIBERRY_BIN:-}" ]]; then checks+=(check_amiga_amiberry); fi
if [[ -n "${DOSBOX_BIN:-}" ]]; then checks+=(check_vga_dosbox); fi
if [[ ${#checks[@]} -eq 0 ]]; then
	echo "Set VICE_BIN (C64), ZESARUX_BIN (ZX Spectrum), AMIBERRY_BIN (Amiga) and/or DOSBOX_BIN (PC VGA)." >&2
	exit 2
fi

# Seconds each check may take: about 4x what it needs.
limit_of() {
	case "$1" in
		check_c64_vice) echo "${CHECK_TIMEOUT:-300}" ;;
		check_zx_zesarux) echo "${CHECK_TIMEOUT:-120}" ;;
		check_amiga_amiberry) echo "${CHECK_TIMEOUT:-1200}" ;;   # ten cases, ~30 s each
		check_vga_dosbox) echo "${CHECK_TIMEOUT:-1500}" ;;   # sixteen cases ~15 s each, three editor ones ~55 s
	esac
}

failed=0
for check in "${checks[@]}"; do
	echo "== ${check}"
	status=0
	limit="$(limit_of "$check")"
	output="$(timeout -k 10 "$limit" "$GODOT_BIN" --headless --path . --script "res://tools/${check}.gd" 2>&1)" || status=$?
	echo "$output" | grep -vE "Case mismatch|open_internal|^ +at: |^Godot Engine|^OpenGL API|^$" || true
	if [[ $status -eq 124 ]]; then
		echo "${check} TIMED OUT: stopped after ${limit} s"
		failed=1
	elif [[ $status -ne 0 ]]; then
		echo "${check} FAILED (exit ${status})"
		failed=1
	fi
done
exit $failed
