#!/usr/bin/env python3
"""Validate the four translations, format placeholders and compiled catalog sources."""
import argparse
import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCALES = ["en", "zh-Hans", "ja", "ko"]
FORMAT = re.compile(r"%(?:\d+\$)?(?:lld|ld|d|f|@|%)")


def rows(path):
    with path.open(encoding="utf-8", newline="") as source:
        reader = csv.reader(source, delimiter="\t", quoting=csv.QUOTE_NONE)
        if next(reader, []) != LOCALES:
            sys.exit(f"Unexpected language headers in {path}")
        for number, row in enumerate(reader, 2):
            if len(row) != len(LOCALES) or any(not text.strip() for text in row):
                sys.exit(f"Incomplete translations in {path}:{number}")
            formats = sorted(FORMAT.findall(row[0]))
            if any(sorted(FORMAT.findall(text)) != formats for text in row[1:]):
                sys.exit(f"Format placeholder mismatch in {path}:{number}")
            yield row


def catalog(paths):
    keys = {}
    for path in paths:
        for row in rows(path):
            # Shared English labels use the primary app glossary in both screens.
            keys.setdefault(row[0], row)
    entries = {
        key: {"extractionState": "manual", "localizations": {
            locale: {"stringUnit": {"state": "translated", "value": value}}
            for locale, value in zip(LOCALES, row)
        }}
        for key, row in sorted(keys.items())
    }
    return {"sourceLanguage": "en", "strings": entries, "version": "1.0"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true", help="Regenerate the String Catalogs")
    write = parser.parse_args().write
    tables = sorted((ROOT / "Localization").glob("*.tsv"), key=lambda p: (p.name != "App.tsv", p.name))
    targets = [(ROOT / "App/Localizable.xcstrings", [p for p in tables if p.name != "Watch.tsv"]),
               (ROOT / "Watch/Localizable.xcstrings", tables),
               (ROOT / "Widget/Localizable.xcstrings", [p for p in tables if p.name in {"Activity.tsv", "WeeklyWidget.tsv"}])]
    for path, sources in targets:
        result = catalog(sources)
        pattern = (r'\bL\("([^"\\]*)"\)' if path.parent.name == "App"
                   else r'\b(?:t|text|configurationDisplayName|description)\("([^"\\]*)"\)')
        literals = set()
        for swift in path.parent.rglob("*.swift"):
            literals.update(re.findall(pattern, swift.read_text()))
        if path.parent.name == "Watch":
            literals.update(row[0] for row in rows(ROOT / "Localization/Watch.tsv"))
            result["strings"] = {key: entry for key, entry in result["strings"].items() if key in literals}
        missing = sorted(literals - result["strings"].keys())
        if missing:
            sys.exit(f"Missing {path.parent.name} localization keys: " + ", ".join(missing))
        expected = json.dumps(result, ensure_ascii=False, indent=2) + "\n"
        if write:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(expected)
        elif not path.exists() or path.read_text() != expected:
            sys.exit(f"Stale {path.relative_to(ROOT)}. Run this script with --write.")
        print(f"{path.relative_to(ROOT)}: {len(result['strings'])} keys in four languages")


if __name__ == "__main__":
    main()
