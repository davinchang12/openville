#!/usr/bin/env python3
"""Adds up the scorecard of docs/plans/mechanics-parity.md and writes the total where the plan names it.

    python3 tools/parity_score.py            write the total
    python3 tools/parity_score.py --check    fail if the plan names another one (CI)
"""
import collections
import pathlib
import re
import sys

PLAN = pathlib.Path(__file__).parent.parent / "docs/plans/mechanics-parity.md"
WORDS = ["zero", "one", "two", "three"]


def scores(text: str) -> list[int]:
    """The "Now" column of the scorecard: its rows are | number | row | benchmark | today | now | next |."""
    card = text[text.index("## 3. The scorecard"):text.index("### The ten core rows at 3")]
    return [int(line.strip("|").split("|")[-2]) for line in card.splitlines() if re.match(r"\| \d+( ●)? \|", line)]


def with_total(text: str) -> str:
    found = scores(text)
    total, most = sum(found), 3 * len(found)
    count = collections.Counter(found)
    spread = ", ".join(f"{WORDS[score]} in {count[score]}" for score in range(4)).replace("zero in", "Zero in")
    text = re.sub(r"card reads \d+ of \d+\.", f"card reads {total} of {most}.", text)
    text = re.sub(r"\*\*Total today: .*", f"**Total today: {total} of {most}** ({len(found)} rows × 3). {spread}.", text)
    return re.sub(r"the one number: \d+ of \d+ today", f"the one number: {total} of {most} today", text)


if __name__ == "__main__":
    before = PLAN.read_text()
    after = with_total(before)
    print(re.search(r"\*\*(Total today: .*)\*\*", after)[1])
    if "--check" in sys.argv and before != after:
        sys.exit("The plan names another total. Run: python3 tools/parity_score.py")
    if before != after:
        PLAN.write_text(after)
