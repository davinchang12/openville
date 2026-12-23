#!/bin/sh
# Fetches the newest pictures CI drew of a branch (tests/look.gd) and prints what they take.
#   tools/fetch_look.sh <branch> <directory>
set -e
run=$(gh run list --branch "$1" --workflow Look --status completed --limit 1 --json databaseId --jq '.[0].databaseId')
gh run download "$run" -D "$2"
for tier in low high; do
	echo "### $tier"
	python3 "$(dirname "$0")/compare_looks.py" "$2/look-$tier-base/base.log" "$2/look-$tier-branch/branch.log"
done
