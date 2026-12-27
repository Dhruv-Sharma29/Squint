#!/usr/bin/env python3
"""A model's characters with Squint's indentation: for every line of outputs/<id>.<model>.txt, the leading whitespace
of the matching line in Squint's output, which Squint measures from the pixels. Writes outputs/<id>.hybrid.txt.

    python3 bench/hybrid.py <data dir> [model system, default qwen3vl-4b]

Lines are matched by their text without whitespace, so blank lines or a brace one side dropped don't shift the rest.
A model line with no close match keeps its own indentation. Text processing only: no model runs.
"""
import difflib
import re
import sys
from pathlib import Path

SIMILAR = 0.6  # a changed line still counts as the same line at this similarity (difflib ratio)


def squeezed(line):
    return re.sub(r"\s+", "", line)


def indent(line):
    return line[: len(line) - len(line.lstrip())]


def merged(model, squint):
    model_lines, squint_lines = model.split("\n"), squint.split("\n")
    matcher = difflib.SequenceMatcher(None, [squeezed(l) for l in model_lines], [squeezed(l) for l in squint_lines],
                                      autojunk=False)
    out = list(model_lines)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag not in ("equal", "replace"):
            continue
        for i in range(i1, i2):
            if not model_lines[i].strip():
                continue
            # The most similar Squint line in the block: the same position for equal blocks.
            j = j1 + (i - i1) if tag == "equal" else max(
                range(j1, j2), key=lambda j: difflib.SequenceMatcher(None, squeezed(model_lines[i]), squeezed(squint_lines[j])).ratio())
            if tag == "equal" or difflib.SequenceMatcher(None, squeezed(model_lines[i]), squeezed(squint_lines[j])).ratio() >= SIMILAR:
                out[i] = indent(squint_lines[j]) + model_lines[i].lstrip()
    return "\n".join(out)


def main():
    data, model = Path(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else "qwen3vl-4b"
    outputs = data / "outputs"
    count = 0
    for model_file in sorted(outputs.glob(f"*.{model}.txt")):
        item = model_file.name.split(".")[0]
        squint_file = outputs / f"{item}.squint.txt"
        if squint_file.exists():
            (outputs / f"{item}.hybrid.txt").write_text(merged(model_file.read_text(), squint_file.read_text()))
            count += 1
    print(f"hybrid: {count} images")


def demo():
    model = "def f(x):\n\tif x:\n\t\treturn 1\n\treturn 0"
    squint = "def f(x):\n    if x:\n\n        retum 1\n    return 0"  # a blank line and a misread Squint added
    assert merged(model, squint) == "def f(x):\n    if x:\n        return 1\n    return 0", merged(model, squint)


if __name__ == "__main__":
    demo()
    main()
