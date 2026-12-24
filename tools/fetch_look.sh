#!/bin/sh
# Fetches the newest pictures CI drew of a branch (tests/look.gd), and main's to hold them
# against, and prints what they take.
#   tools/fetch_look.sh <branch> <new directory>
# They are then in <directory>/look-<tier>-branch/branch and .../look-<tier>-base/base.
set -e
newest() {
	gh run list --branch "$1" --workflow Look --status "$2" --limit 1 $3 --json databaseId --jq '.[0].databaseId // empty'
}
if [ "$1" = --run ]; then
	run=$2
	shift
else
	run=$(newest "$1" completed)
fi
out=$2
main=$(newest main success "--event push")
gather() {  # <run> <side>
	gh run download "$1" --pattern 'look-*' -D "$out/$2"
	for tier in low high; do
		mkdir -p "$out/look-$tier-$2/$2"
		cat "$out/$2/look-$tier"-*/drawn.log > "$out/look-$tier-$2/$2.log"
		mv "$out/$2/look-$tier"-*/*.png "$out/look-$tier-$2/$2/"
	done
	rm -r "$out/$2"
}
gather "$run" branch
[ -z "$main" ] || gather "$main" base
for tier in low high; do
	echo "### $tier"
	python3 "$(dirname "$0")/compare_looks.py" "$out/look-$tier-base/base.log" "$out/look-$tier-branch/branch.log"
	echo
done
