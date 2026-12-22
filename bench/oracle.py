#!/usr/bin/env python3
"""The most Squint could gain by choosing among Vision's alternative readings of a line (plan 4a, step 1).

Vision offers alternatives only with language correction on, which Squint's Code Mode turns off. So for each row of
text this compares Code Mode's reading (correction off) with every combination of the up to 10 correction-on candidates
of the row's pieces. A row counts as fixable when its Code Mode reading is wrong and some combination is exactly right.
Whitespace is ignored throughout: Squint rebuilds spacing from the pixels, and alternatives can't change it.

    swift bench/Candidates.swift bench/data-dev/images /tmp/candidates.json
    python3 bench/oracle.py bench/data-dev /tmp/candidates.json

Development set only: this decides whether to build anything, so it must not look at the test sets.
"""
import itertools
import json
import math
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from score import distance  # noqa: E402

COMBINATIONS = 2000  # per row; candidates are cut from the bottom until the product fits


def squeezed(text, numbered):
    text = re.sub(r"\s+", "", text)
    return re.sub(r"^\d+", "", text) if numbered else text  # the editor's line number, read into the row


def rows(observations):
    """Observations grouped into rows by their vertical centre, each row left to right."""
    if not observations:
        return []
    height = sorted(o["h"] for o in observations)[len(observations) // 2]
    grouped = []
    for o in sorted(observations, key=lambda o: -o["y"]):
        if grouped and abs(grouped[-1][0]["y"] - o["y"]) < height / 2:
            grouped[-1].append(o)
        else:
            grouped.append([o])
    return [sorted(row, key=lambda o: o["x"]) for row in grouped]


def combinations(row, numbered):
    lists = [o["candidates"] for o in row]
    while math.prod(map(len, lists)) > COMBINATIONS:
        longest = max(range(len(lists)), key=lambda i: len(lists[i]))
        lists[longest] = lists[longest][:-1]
    return {squeezed("".join(parts), numbered) for parts in itertools.product(*lists)}


def main():
    data, candidates_file = Path(sys.argv[1]), Path(sys.argv[2])
    manifest = {item["id"]: item for item in json.loads((data / "manifest.json").read_text())}
    readings = json.loads(candidates_file.read_text())
    totals = dict(rows=0, unaligned=0, wrong=0, fixable=0, squint_has=0, on_top_right=0, on_top_breaks=0)
    fixed_images, examples = set(), []
    completed = []  # images where choosing alternatives would leave no wrong row Squint doesn't already fix

    for image, reading in sorted(readings.items()):
        numbered = manifest[image]["line_numbers"]
        truth = [squeezed(line, False) for line in (data / "truth" / f"{image}.txt").read_text().splitlines()]
        truth = [line for line in truth if line]
        squint_file = data / "outputs" / f"{image}.squint.txt"
        squint = {squeezed(line, False) for line in squint_file.read_text().splitlines()} if squint_file.exists() else None
        on_rows = rows(reading["on"])
        gains, left = 0, 0

        for row in rows(reading["off"]):
            off = squeezed("".join(o["candidates"][0] for o in row), numbered)
            if not off:
                continue
            target = min(truth, key=lambda line: distance(off, line))
            if distance(off, target) > max(2, len(target) // 3):
                totals["unaligned"] += 1  # a misread too far gone to say which line it is, or not code
                continue
            totals["rows"] += 1
            y = sum(o["y"] for o in row) / len(row)
            match = min(on_rows, key=lambda r: abs(sum(o["y"] for o in r) / len(r) - y), default=None)
            on_top = squeezed("".join(o["candidates"][0] for o in match), numbered) if match else ""
            if off == target:
                totals["on_top_breaks"] += on_top != target
                continue
            totals["wrong"] += 1
            totals["on_top_right"] += on_top == target
            already = squint is not None and target in squint
            fixable = bool(match) and target in combinations(match, numbered)
            gains += fixable and not already
            left += not fixable and not already
            if fixable:
                totals["fixable"] += 1
                fixed_images.add(image)
                totals["squint_has"] += already
                if not already and len(examples) < 15:
                    examples.append((image, off, target))

        if gains and not left:
            completed.append(image)

    t = totals
    right = t["rows"] - t["wrong"]
    print(f"Images: {len(readings)}. Rows matched to a line of the source: {t['rows']} ({t['unaligned']} not matched)")
    print(f"Code Mode's reading wrong (ignoring spaces): {t['wrong']} of {t['rows']} rows")
    print(f"  Fixable by some correction-on alternative (the oracle): {t['fixable']} of {t['wrong']}"
          f" ({t['fixable'] / max(t['wrong'], 1):.0%}), in {len(fixed_images)} images")
    print(f"    of which Squint's repairs already produce the right line: {t['squint_has']}")
    print(f"    net ceiling: {t['fixable'] - t['squint_has']} rows")
    print(f"  Fixed by simply turning correction on (its first reading): {t['on_top_right']}")
    print(f"Rows Code Mode reads right that correction-on's first reading breaks: {t['on_top_breaks']} of {right}")
    print(f"Images whose every remaining wrong row an alternative fixes: {len(completed)} {completed}")
    for image, off, target in examples:
        print(f"  {image}: {off!r} -> {target!r}")


if __name__ == "__main__":
    main()
