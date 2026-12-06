#!/bin/sh
# Parses every GDScript file and prints real errors. Godot hangs on a script error during
# a test run instead of exiting, so run this first: it takes seconds.
#   GODOT=/path/to/godot tools/check_scripts.sh
# Autoloads (Content, Materials, Audio, GameState, Nearby) can't resolve in --check-only mode;
# only those errors are filtered out.
GODOT=${GODOT:-godot}
# A binary that does not run would make every file "pass": no output, so no errors.
if ! "$GODOT" --version >/dev/null 2>&1; then
	echo "Godot does not run: '$GODOT'. Set GODOT=/path/to/godot." >&2
	exit 2
fi
# macOS ships no `timeout`; fall back to coreutils' gtimeout, then to perl's alarm.
limited() {
	if command -v timeout >/dev/null 2>&1; then
		timeout 60 "$@"
	elif command -v gtimeout >/dev/null 2>&1; then
		gtimeout 60 "$@"
	else
		perl -e 'alarm shift; exec @ARGV' 60 "$@"
	fi
}
status=0
for f in $(git ls-files '*.gd') $(git ls-files --others --exclude-standard '*.gd'); do
	out=$(limited "$GODOT" --headless --path . --check-only --script "$f" 2>&1 |
		grep -E "SCRIPT ERROR" |
		grep -v -E "Identifier not found: (Content|Materials|Audio|GameState|Nearby)$|Failed to compile depended scripts")
	if [ -n "$out" ]; then
		echo "$f:"
		echo "$out"
		status=1
	fi
done
[ $status -eq 0 ] && echo "All scripts parse."
exit $status
