#!/usr/bin/env bash
# Runs the emulator checks (M7-14, docs/EMULATOR_CHECKS.md): PixelForge's
# exports shown by emulators and compared pixel for pixel. Each check runs when
# its emulator is given; at least one must be.
#   VICE_BIN     VICE's x64sc (C64)            .../vice/bin/x64sc
#   ZESARUX_BIN  ZEsarUX's binary (ZX Spectrum) .../zesarux.app/Contents/MacOS/zesarux
# A VICE window may open briefly (minimized) for each C64 case; ZEsarUX runs
# without one.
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
if [[ ${#checks[@]} -eq 0 ]]; then
	echo "Set VICE_BIN (C64) and/or ZESARUX_BIN (ZX Spectrum)." >&2
	exit 2
fi

failed=0
for check in "${checks[@]}"; do
	echo "== ${check}"
	status=0
	output="$("$GODOT_BIN" --headless --path . --script "res://tools/${check}.gd" 2>&1)" || status=$?
	echo "$output" | grep -vE "Case mismatch|open_internal|^ +at: |^Godot Engine|^OpenGL API|^$" || true
	if [[ $status -ne 0 ]]; then
		echo "${check} FAILED (exit ${status})"
		failed=1
	fi
done
exit $failed
