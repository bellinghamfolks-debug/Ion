#!/usr/bin/env python3
"""Checks that every reciter's audio answers on each of its hosts.

Usage: check_reciters.py reciters.json

For each reciter and each URL template it requests the first ayah of the Quran
(also the basmala played before other surahs), Ayat al-Kursi and the last ayah,
and fails if a primary host does not serve audio. A fallback host that fails is
reported but does not fail the check (it is only used when the primary fails).
"""
import json
import sys
import urllib.request

SAMPLES = [(1, 1), (2, 255), (114, 6)]


def url(template: str, surah: int, ayah: int) -> str:
    return template.replace("{surah3}", f"{surah:03d}").replace("{ayah3}", f"{ayah:03d}")


def answers(u: str) -> str | None:
    req = urllib.request.Request(u, headers={"User-Agent": "MihrabContentCheck/1.0", "Range": "bytes=0-1023"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            kind = r.headers.get("Content-Type", "")
            body = r.read(1024)
            if r.status not in (200, 206):
                return f"HTTP {r.status}"
            if "audio" not in kind and not body.startswith((b"ID3", b"\xff\xfb", b"\xff\xf3", b"\xff\xf2")):
                return f"not audio ({kind})"
            return None
    except Exception as e:  # noqa: BLE001
        return str(e)


def main(path: str) -> int:
    data = json.load(open(path, encoding="utf-8"))
    broken = []
    for r in data["reciters"]:
        templates = [r["urlTemplate"]] + list(r.get("fallbackTemplates", []))
        for i, t in enumerate(templates):
            errors = [f"{s}:{a} {e}" for s, a in SAMPLES if (e := answers(url(t, s, a)))]
            role = "primary" if i == 0 else "fallback"
            print(f"{'OK ' if not errors else 'BAD'} {r['id']:22} {role:8} {t.split('/')[2]}  {'; '.join(errors)}")
            if errors and i == 0:
                broken.append(r["id"])
    if broken:
        print("Primary audio missing for: " + ", ".join(broken), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
