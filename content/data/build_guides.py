#!/usr/bin/env python3
"""Builds ios/Mihrab/Resources/Content/guides.json from guides_source.py and checks it.

  python3 content/data/build_guides.py          write the file
  python3 content/data/build_guides.py --check  fail if it is out of date or invalid
"""
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import adhkar_source  # noqa: E402
import guides_source as src  # noqa: E402

OUT = HERE.parents[1] / "ios" / "Mihrab" / "Resources" / "Content" / "guides.json"
AYAH_COUNTS = {1: 7, 2: 286, 4: 176, 22: 78, 51: 60, 97: 5}


def texts(node, path):
    """Every seven-language text with where it is."""
    if isinstance(node, dict):
        if "ar" in node:
            yield path, node
            return
        for k, v in node.items():
            yield from texts(v, f"{path}.{k}")
    elif isinstance(node, list):
        for v in node:
            yield from texts(v, f"{path}.{v.get('id', '?')}" if isinstance(v, dict) else path)


def build():
    errors = []
    duas = {x["id"] for xs in adhkar_source.duas.values() for x in xs}
    duas |= {x["id"] for _, _, xs in adhkar_source.ADHKAR_CATEGORIES for x in xs}
    seen = set()
    for g in src.GUIDES:
        if g["id"] in seen:
            errors.append(f"duplicate guide {g['id']}")
        seen.add(g["id"])
        for path, text in texts(g, g["id"]):
            for lang in src.LANGS:
                if not text.get(lang, "").strip():
                    errors.append(f"{path}: no {lang}")
        ids = [i["id"] for s in g["sections"] if s["id"] != "prohibitions" for i in s["items"]]
        if len(ids) != len(set(ids)):
            errors.append(f"{g['id']}: duplicate item ids")
        for s in g["sections"]:
            for i in s["items"]:
                for d in i.get("duas", []):
                    if d not in duas:
                        errors.append(f"{g['id']}.{i['id']}: unknown dua {d}")
                q = i.get("quran")
                if q and not (1 <= q["from"] <= q["to"] <= AYAH_COUNTS[q["surah"]]):
                    errors.append(f"{g['id']}.{i['id']}: no such ayah")
    return {"version": 1, "reviewStatus": "pending", "guides": src.GUIDES}, errors


def main():
    data, errors = build()
    if errors:
        print("guides build: FAILED", *errors, sep="\n - ")
        return 1
    text = json.dumps(data, ensure_ascii=False, indent=1) + "\n"
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print("guides.json is out of date — run content/data/build_guides.py")
            return 1
        print("guides.json: OK")
        return 0
    OUT.write_text(text, encoding="utf-8")
    print("wrote", len(data["guides"]), "guides")
    return 0


if __name__ == "__main__":
    sys.exit(main())
