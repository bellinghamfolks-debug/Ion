#!/usr/bin/env python3
"""The version of the whole content, for updates without a new app.

The content is every file an update may replace (ContentFiles.names in the app).
  content_version.py           fails when the content changed and its version did not
  content_version.py --write   raises the version when the content changed
"""
from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RESOURCES = ROOT / "EnglishNova" / "Resources"
RECORD = RESOURCES / "Curriculum" / "content_version.json"
FOLDERS = {"curriculum": "Curriculum", "translations": "LocalizationData", "placement_bank": "Placement", "ielts_bank": "IELTS"}


def names() -> list[str]:
    swift = (ROOT / "EnglishNova/Core/Persistence/ContentFiles.swift").read_text(encoding="utf-8")
    library = re.findall(r'"(\w+)"', re.search(r"static let library = \[(.*?)\]", swift, re.S)[1])
    folders = dict(re.findall(r'"(\w+)": "(\w+)"', re.search(r"private static let folders = \[(.*?)\]", swift, re.S)[1]))
    if folders != FOLDERS:
        raise SystemExit("content_version.py and ContentFiles.swift name different folders")
    return library + sorted(FOLDERS)


def path(name: str) -> Path:
    return RESOURCES / FOLDERS.get(name, "Library") / f"{name}.json"


def files() -> dict[str, bytes]:
    return {name: path(name).read_bytes() for name in names()}


def fingerprint(content: dict[str, bytes]) -> str:
    digest = hashlib.sha256()
    for name in sorted(content):
        digest.update(f"{name} {hashlib.sha256(content[name]).hexdigest()}\n".encode())
    return digest.hexdigest()


def record() -> dict:
    return json.loads(RECORD.read_text(encoding="utf-8"))


def problem() -> str | None:
    shipped = {p.stem for p in (RESOURCES / "Library").glob("*.json")} - {"daily_words"}   # the widget has its own copy
    unnamed = shipped - set(names())
    if unnamed:
        return f"files no update could replace: {sorted(unnamed)}"
    if record()["fingerprint"] != fingerprint(files()):
        return "the content changed: run Scripts/content_version.py --write"
    return None


if __name__ == "__main__":
    if "--write" in sys.argv:
        now = fingerprint(files())
        old = record() if RECORD.exists() else {"version": 2, "fingerprint": ""}   # 2 was the last version of the lessons alone
        if old["fingerprint"] != now:
            RECORD.write_text(json.dumps({"version": old["version"] + 1, "fingerprint": now}, indent=2) + "\n", encoding="utf-8")
        print("content version", record()["version"])
    elif problem():
        raise SystemExit(problem())
    else:
        print("content version", record()["version"], "ok")
