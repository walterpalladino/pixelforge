#!/usr/bin/env bash
# Runs the checks that need a real screen (the GPU draws, so not headless):
# the layer shader against the palette, Gate M3 (playback, pause and scrub
# match each other and the CPU compositor), and the Godot asset export running in
# a new game project, and the M6-15 performance check (32 layers at 640×480
# and 1024×1024). A window opens briefly for each.
# Usage: GODOT_BIN=/path/to/godot tools/run_gpu_checks.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ -z "${GODOT_BIN:-}" || ! -x "${GODOT_BIN}" ]]; then
	echo "Set GODOT_BIN to the Godot executable." >&2
	exit 2
fi

failed=0
for check in check_layer_shader check_m3_gate check_godot_export check_performance; do
	echo "== ${check}"
	status=0
	output="$("$GODOT_BIN" --path . --script "res://tools/${check}.gd" 2>&1)" || status=$?
	echo "$output" | grep -vE "Case mismatch|open_internal|^ +at: |^Godot Engine|^OpenGL API|^$" || true
	if [[ $status -ne 0 ]]; then
		echo "${check} FAILED (exit ${status})"
		failed=1
	fi
done
exit $failed
