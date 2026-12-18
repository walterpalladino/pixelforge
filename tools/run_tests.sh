#!/usr/bin/env bash
# Imports the project, compiles every script and runs the tests headless.
# Usage: GODOT_BIN=/path/to/godot tools/run_tests.sh [test path, default res://tests]
#
# Every step runs under a time limit, so a test caught in a loop fails the run
# instead of hanging it. The whole suite runs in about a minute; the limits leave
# room for a slower machine. TEST_TIMEOUT (seconds) overrides the limit of the
# test step. Each test case is also limited by gdUnit's test_timeout_seconds
# (project.godot), but that one only stops tests that await.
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

TARGET="${1:-res://tests}"
IMPORT_LIMIT=120   # the first import of a fresh checkout is the slow one
COMPILE_LIMIT=60
if [[ "$TARGET" == "res://tests" || "$TARGET" == "res://tests/" ]]; then
	TEST_LIMIT="${TEST_TIMEOUT:-240}"   # the whole suite: about 60 s
else
	TEST_LIMIT="${TEST_TIMEOUT:-90}"    # one suite or folder: the slowest is about 15 s
fi

# Runs a command, killing it after $1 seconds (exit status 124).
limited() {
	local seconds="$1"
	shift
	if command -v timeout >/dev/null; then
		timeout -k 5 "$seconds" "$@"
	else
		perl -e '$SIG{ALRM} = sub { kill "KILL", $pid; exit 124 }; $pid = fork // die;
			unless ($pid) { exec @ARGV[1..$#ARGV] or die } alarm $ARGV[0]; waitpid $pid, 0; exit($? >> 8)' \
			"$seconds" "$@"
	fi
}

# Stops the run when a step went past its limit.
check_limit() {
	local status="$1" step="$2" seconds="$3"
	if [[ "$status" == 124 ]]; then
		echo "TIMED OUT: $step stopped after $seconds s." >&2
		exit 124
	fi
}

echo "== Import"
# In a fresh checkout Godot loads the theme before importing the icons and font it
# uses, and complains. Once they are imported, a second run shows only real errors.
if [[ ! -d .godot/imported ]]; then
	status=0
	first_import="$(limited "$IMPORT_LIMIT" "$GODOT_BIN" --headless --path . --quiet --import 2>&1)" || status=$?
	if [[ "$status" != 0 ]]; then
		echo "$first_import"
		check_limit "$status" "The first import" "$IMPORT_LIMIT"
		exit 1
	fi
fi
status=0
limited "$IMPORT_LIMIT" "$GODOT_BIN" --headless --path . --quiet --import || status=$?
check_limit "$status" "The import" "$IMPORT_LIMIT"
[[ "$status" == 0 ]] || exit "$status"

echo "== Compile every script"
status=0
limited "$COMPILE_LIMIT" "$GODOT_BIN" --headless --path . --script res://tools/check_scripts.gd 2>&1 | hide_known_noise \
	|| status="${PIPESTATUS[0]}"
check_limit "$status" "Compiling the scripts" "$COMPILE_LIMIT"
[[ "$status" == 0 ]] || exit "$status"

echo "== Tests (limit ${TEST_LIMIT} s)"
# The refused debug connection stops Godot waiting at a debugger prompt on errors.
status=0
limited "$TEST_LIMIT" "$GODOT_BIN" --headless --path . --debug --remote-debug tcp://127.0.0.1:0 \
	--script res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
	--ignoreHeadlessMode --continue --add "$TARGET" --report-directory res://reports --report-count 1 2>&1 | hide_known_noise \
	|| status="${PIPESTATUS[0]}"
check_limit "$status" "The tests" "$TEST_LIMIT"
exit "$status"
