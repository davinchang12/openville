#!/bin/sh
# Parses every GDScript file and prints real errors. Godot hangs on a script error during
# a test run instead of exiting, so run this first: it takes seconds.
#   GODOT=/path/to/godot tools/check_scripts.sh
# Autoloads (Content, Materials, Audio, GameState) can't resolve in --check-only mode;
# only those errors are filtered out.
GODOT=${GODOT:-godot}
status=0
for f in $(git ls-files '*.gd') $(git ls-files --others --exclude-standard '*.gd'); do
	out=$(timeout 60 "$GODOT" --headless --path . --check-only --script "$f" 2>&1 |
		grep -E "SCRIPT ERROR" |
		grep -v -E "Identifier not found: (Content|Materials|Audio|GameState)$|Failed to compile depended scripts")
	if [ -n "$out" ]; then
		echo "$f:"
		echo "$out"
		status=1
	fi
done
[ $status -eq 0 ] && echo "All scripts parse."
exit $status
