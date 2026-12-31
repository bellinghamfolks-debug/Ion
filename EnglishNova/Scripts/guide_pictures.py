#!/usr/bin/env python3
"""Puts the guide's pictures in the app's assets.

    git fetch origin ui-results/guide && git worktree add --detach /tmp/guide FETCH_HEAD
    python3 Scripts/guide_pictures.py /tmp/guide

The pictures come from the "EnglishNova guide pictures" workflow, which photographs the real screens in Arabic and English.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "EnglishNova" / "Assets.xcassets" / "Guide"
WIDTH = 780  # sharp at 260 points on a 3x screen


def names() -> list[str]:
    source = (ROOT / "EnglishNova" / "Features" / "Settings" / "GuidePictures.swift").read_text(encoding="utf-8")
    return [n.strip() for n in re.search(r"    case ([^\n]+)", source).group(1).split(",")]


def main(folder: Path) -> int:
    from PIL import Image

    missing = []
    info = {"author": "xcode", "version": 1}
    ASSETS.mkdir(parents=True, exist_ok=True)
    (ASSETS / "Contents.json").write_text(json.dumps({"info": info}, indent=2) + "\n")
    for name in names():
        for language in ("ar", "en"):
            source = folder / f"{name}-{language}.png"
            if not source.exists():
                missing.append(source.name)
                continue
            picture = Image.open(source).convert("RGB")
            picture = picture.resize((WIDTH, round(picture.height * WIDTH / picture.width)), Image.LANCZOS)
            target = ASSETS / f"guide-{name}-{language}.imageset"
            target.mkdir(exist_ok=True)
            picture.save(target / f"{name}-{language}.jpg", quality=80, optimize=True, progressive=True)
            (target / "Contents.json").write_text(json.dumps(
                {"images": [{"filename": f"{name}-{language}.jpg", "idiom": "universal", "scale": "3x"}], "info": info}, indent=2) + "\n")
    print("missing:", ", ".join(missing) or "none")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1])))
