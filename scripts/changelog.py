#!/usr/bin/env python3
"""Build the public changelog from versioned change notes and link each release specification."""
from pathlib import Path
import sys
root = Path(__file__).resolve().parents[1]
entries = sorted((root / "docs/changes").glob("*.md"), key=lambda file: tuple(map(int, file.stem.split("."))), reverse=True)
sections = []
for entry in entries:
    spec = Path("docs/specs") / entry.name
    if not (root / spec).is_file():
        sys.exit(f"Missing release specification: {spec}")
    sections.append(f"## {entry.stem}\n\n{entry.read_text().strip()}\n\n[Release specification]({spec.as_posix()})")
result = "# Changelog\n\n" + "\n\n".join(sections) + "\n"
destination = root / "CHANGELOG.md"
if "--check" in sys.argv:
    if not destination.exists() or destination.read_text() != result:
        sys.exit("Run python3 scripts/changelog.py to refresh CHANGELOG.md")
else:
    destination.write_text(result)
