#!/usr/bin/env bash
# Imports the project, compiles every script and runs the tests headless.
# Usage: GODOT_BIN=/path/to/godot tools/run_tests.sh [test path, default res://tests]
set -euo pipefail

cd "$(dirname "$0")/.."

if [[ -z "${GODOT_BIN:-}" || ! -x "${GODOT_BIN}" ]]; then
	echo "Set GODOT_BIN to the Godot executable." >&2
	exit 2
fi

# Reports hold images; .gdignore keeps Godot from importing them.
rm -rf reports/golden
mkdir -p reports
touch reports/.gdignore

# Drops messages that Godot prints on every run and that mean nothing here:
# objects left over at exit, and the refused debug connection below.
hide_known_noise() {
	awk '
		skip && /^ +at: / { skip = 0; next }
		{ skip = 0 }
		/^WARNING: [0-9]+ ObjectDB instances were leaked at exit/ { skip = 1; next }
		/^ERROR: [0-9]+ resources still in use at exit/ { skip = 1; next }
		/^ERROR: The remote port number must be between/ { skip = 1; next }
		/^ERROR: Remote Debugger: Unable to connect to host .127\.0\.0\.1:0/ { skip = 1; next }
		{ print; fflush() }
	'
}

echo "== Import"
# In a fresh checkout Godot loads the theme before importing the icons and font it
# uses, and complains. Once they are imported, a second run shows only real errors.
if [[ ! -d .godot/imported ]]; then
	first_import="$("$GODOT_BIN" --headless --path . --quiet --import 2>&1)" || {
		echo "$first_import"
		exit 1
	}
fi
"$GODOT_BIN" --headless --path . --quiet --import

echo "== Compile every script"
"$GODOT_BIN" --headless --path . --script res://tools/check_scripts.gd 2>&1 | hide_known_noise

echo "== Tests"
# The refused debug connection stops Godot waiting at a debugger prompt on errors.
"$GODOT_BIN" --headless --path . --debug --remote-debug tcp://127.0.0.1:0 \
	--script res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
	--ignoreHeadlessMode --continue --add "${1:-res://tests}" --report-directory res://reports --report-count 1 2>&1 | hide_known_noise
