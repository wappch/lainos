#!/usr/bin/env python3
"""Back up and neutralize existing SDDM theme selectors, preserving other keys."""
from hashlib import sha256
from pathlib import Path
import re
import shutil
import sys

transaction = Path(sys.argv[1])
path = Path(sys.argv[2])
if path.is_symlink() or not path.is_file():
    raise SystemExit(0)

text = path.read_text(encoding="utf-8")
section = ""
changed = False
output = []
for line in text.splitlines(keepends=True):
    match = re.match(r"^\s*\[([^]]+)\]", line)
    if match:
        section = match.group(1).strip().lower()
    current = re.match(r"^(\s*Current\s*=)(.*?)(\r?\n)?$", line, re.IGNORECASE)
    if section == "theme" and current and "lainos-kawaiki" not in current.group(2):
        ending = current.group(3) or ""
        line = f"# LainOS backed up previous SDDM theme selector: {current.group(1)}{current.group(2)}{ending}"
        changed = True
    output.append(line)

if changed:
    digest = sha256(str(path).encode()).hexdigest()
    backup = transaction / "system" / "sddm-conflicts" / digest / path.name
    backup.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    shutil.copy2(path, backup)
    list_path = transaction / "system" / "sddm-conflicts.list"
    with list_path.open("a", encoding="utf-8") as stream:
        stream.write(f"{path}\t{backup}\n")
    path.write_text("".join(output), encoding="utf-8")
