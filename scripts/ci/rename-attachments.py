"""Give exported XCTest attachments readable names and update their manifest."""

import json
import os
from pathlib import Path
import re
import sys
import tempfile


def readable_name(item, test, extension):
    name = item.get("name") or item.get("attachmentName") or item.get("suggestedHumanReadableName")
    if not name:
        return None
    # Some extensionless diagnostics contain periods in a timestamp. Only strip the actual file suffix.
    if extension and name.endswith(extension):
        name = name[:-len(extension)]
    name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}$", "", name)
    if item.get("isAssociatedWithFailure"):
        test_name = str(test.get("testIdentifier", "test")).split("/")[-1].replace("(", "").replace(")", "")
        name = f"failure-{test_name}-{name}"
    return re.sub(r"[^\w.\-]+", "-", name, flags=re.UNICODE).strip("-.") or "attachment"


def rename_attachments(directory):
    manifest = directory / "manifest.json"
    document = json.loads(manifest.read_text(encoding="utf-8"))
    entries = [document] if isinstance(document, dict) else document
    originals = set()
    referenced = set()
    count = 0
    for test in entries:
        for item in test.get("attachments", []):
            exported = item.get("exportedFileName")
            if not exported:
                continue
            source = directory / exported
            if not source.is_file():
                raise FileNotFoundError(f"Missing attachment listed in {manifest}: {exported}")
            base = readable_name(item, test, source.suffix)
            target = source
            # An already-renamed extensionless file can contain periods and gain an apparent suffix.
            if base and not re.fullmatch(re.escape(base) + r"(?:-\d+)?", source.name):
                target = directory / (base + source.suffix)
                counter = 2
                while target.exists() and not source.samefile(target):
                    target = directory / f"{base}-{counter}{source.suffix}"
                    counter += 1
            if target != source:
                # Keep the previous manifest usable until its atomic replacement succeeds.
                if not target.exists():
                    os.link(source, target)
                originals.add(source)
                item["exportedFileName"] = target.name
                count += 1
            referenced.add(target)

    if count:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=directory, delete=False) as handle:
            temporary = Path(handle.name)
            try:
                json.dump(document, handle, ensure_ascii=False, indent=2)
                handle.write("\n")
                handle.flush()
                os.fsync(handle.fileno())
                os.replace(temporary, manifest)
            finally:
                temporary.unlink(missing_ok=True)
        for source in originals - referenced:
            source.unlink()
    print(f"Renamed {count} attachments in {directory}")


if __name__ == "__main__":
    rename_attachments(Path(sys.argv[1]))
