#!/usr/bin/env python3
"""Print the CHANGELOG.md section of one version."""

import pathlib
import sys


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <version>", file=sys.stderr)
        return 2
    version = sys.argv[1]
    try:
        lines = pathlib.Path("CHANGELOG.md").read_text(encoding="utf-8").splitlines()
    except FileNotFoundError:
        raise SystemExit("CHANGELOG.md is missing")

    sections: list[list[str]] = []
    inside = fenced = False
    for line in lines:
        if line.startswith("```"):
            fenced = not fenced
        if line.startswith("## ") and not fenced:
            inside = line.rstrip() == f"## {version}"
            if inside:
                sections.append([])
        elif inside:
            sections[-1].append(line)

    if len(sections) != 1:
        raise SystemExit(f"CHANGELOG.md needs exactly one '## {version}' section, found {len(sections)}")
    notes = "\n".join(sections[0]).strip()
    if not notes:
        raise SystemExit(f"the '## {version}' section of CHANGELOG.md is empty")
    print(notes)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
