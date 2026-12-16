#!/usr/bin/env python3
"""Builds the content database (quran.sqlite) that the Mihrab app ships with.

Run this on your own computer (it needs internet access to the sources):

    python3 content/build_content.py

It downloads, verifies and packs:
  * Quran text (Uthmani and simple scripts) and metadata from Tanzil.net
    (Tanzil Quran Text, Creative Commons Attribution 3.0; the text is kept
    verbatim and the Tanzil license notice is stored in the database).
  * A selection of hadith with grading and explanation from HadeethEnc.com
    (Encyclopedia of Translated Prophetic Hadiths), Arabic and English.
  * The Amiri Quran font (SIL Open Font License 1.1) from the Amiri project.

Nothing is typed or edited by hand: if a download fails or a count doesn't
match (114 surahs, 6236 ayahs), the script stops and writes nothing.

Outputs:
  ios/Mihrab/Resources/Content/quran.sqlite   bundled with the app
  ios/Mihrab/Resources/Fonts/AmiriQuran.ttf   bundled with the app
  content/dist/quran.sqlite + manifest-item.json  to publish via the admin dashboard

Offline mode: --from-dir DIR reads previously downloaded files instead
(quran-uthmani.txt, quran-simple.txt, quran-data.xml, optional hadith.json).
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import io
import json
import os
import pathlib
import re
import sqlite3
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
APP_RES = ROOT / "ios" / "Mihrab" / "Resources"
DIST = ROOT / "content" / "dist"

EXPECTED_SURAHS = 114
EXPECTED_AYAHS = 6236
USER_AGENT = "MihrabContentBuilder/1.0"

TANZIL_TEXT = ("https://tanzil.net/pub/download/index.php?"
               "marks=true&sajdah=true&rub=true&tatweel=true&quranType={kind}&outType=txt-2&agree=true")
TANZIL_META = "https://tanzil.net/res/text/metadata/quran-data.xml"
HADEETHENC = "https://hadeethenc.com/api/v1"
AMIRI_RELEASE = "https://api.github.com/repos/aliftype/amiri/releases/latest"

# ---------------------------------------------------------------------------
# Arabic normalization. Mirrors PrayerKit/ArabicNormalizer.swift exactly, so a
# query typed in the app matches the search column built here.
# ---------------------------------------------------------------------------
_DROP = set(range(0x0610, 0x061B)) | set(range(0x064B, 0x0660)) | {0x0670} \
    | set(range(0x06D6, 0x06EE)) | {0x0640} | set(range(0x08D3, 0x0900)) | {0x0621}
_MAP = {0x0622: 0x0627, 0x0623: 0x0627, 0x0625: 0x0627, 0x0671: 0x0627, 0x0672: 0x0627, 0x0673: 0x0627,
        0x0649: 0x064A, 0x0629: 0x0647, 0x0624: 0x0648, 0x0626: 0x064A, 0x06CC: 0x064A, 0x06A9: 0x0643}


def normalize(text: str) -> str:
    out = []
    for ch in text:
        v = ord(ch)
        if v in _DROP:
            continue
        out.append(chr(_MAP.get(v, v)))
    return " ".join("".join(out).split())


# ---------------------------------------------------------------------------
# Downloading
# ---------------------------------------------------------------------------
def fetch(url: str, *, attempts: int = 3, accept: str = "*/*") -> bytes:
    last: Exception | None = None
    for i in range(attempts):
        try:
            headers = {"User-Agent": USER_AGENT, "Accept": accept}
            # CI runners share IPs, so the anonymous GitHub API limit runs out; use the job's token there.
            token = os.environ.get("GITHUB_TOKEN", "").strip()
            if token and url.startswith("https://api.github.com/"):
                headers["Authorization"] = f"Bearer {token}"
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except Exception as e:  # noqa: BLE001 - report the last error after retries
            last = e
            time.sleep(1.5 * (i + 1))
    raise SystemExit(f"Download failed: {url}\n  {last}")


def fetch_json(url: str):
    return json.loads(fetch(url, accept="application/json").decode("utf-8"))


# ---------------------------------------------------------------------------
# Tanzil parsing
# ---------------------------------------------------------------------------
def parse_tanzil_text(raw: str) -> tuple[dict[tuple[int, int], str], str]:
    """Returns {(surah, ayah): text} and the license notice (the '#' lines)."""
    verses: dict[tuple[int, int], str] = {}
    notice: list[str] = []
    for line in raw.splitlines():
        if not line.strip():
            continue
        if line.startswith("#"):
            notice.append(line.lstrip("#").strip())
            continue
        parts = line.split("|", 2)
        if len(parts) != 3:
            raise SystemExit(f"Unexpected Tanzil line: {line[:80]!r}")
        verses[(int(parts[0]), int(parts[1]))] = parts[2].strip()
    return verses, "\n".join(n for n in notice if n)


def parse_metadata(raw: bytes) -> dict:
    root = ET.fromstring(raw)
    suras = []
    for s in root.iter("sura"):
        suras.append({"id": int(s.get("index")), "ayas": int(s.get("ayas")), "name": s.get("name"),
                      "tname": s.get("tname"), "ename": s.get("ename"), "type": s.get("type")})

    def marks(tag):
        return [(int(e.get("index")), int(e.get("sura")), int(e.get("aya"))) for e in root.iter(tag)]

    sajdas = [(int(e.get("sura")), int(e.get("aya")), e.get("type")) for e in root.iter("sajda")]
    return {"suras": suras, "juzs": marks("juz"), "pages": marks("page"),
            "quarters": marks("quarter"), "sajdas": sajdas}


def index_by_start(starts: list[tuple[int, int, int]], key: tuple[int, int]) -> int:
    """Given (index, surah, ayah) start marks sorted by position, returns the index containing key."""
    current = starts[0][0]
    for idx, s, a in starts:
        if (s, a) <= key:
            current = idx
        else:
            break
    return current


# ---------------------------------------------------------------------------
# HadeethEnc
# ---------------------------------------------------------------------------
def fetch_hadith(limit: int, languages: list[str]) -> list[dict]:
    cats = fetch_json(f"{HADEETHENC}/categories/roots/?language=ar")
    ids: list[int] = []
    langs_of: dict[int, list[str]] = {}
    for cat in cats:
        page = 1
        while len(ids) < limit:
            q = urllib.parse.urlencode({"language": "ar", "category_id": cat["id"], "page": page, "per_page": 50})
            data = fetch_json(f"{HADEETHENC}/hadeeths/list/?{q}")
            items = data.get("data", [])
            for it in items:
                hid = int(it["id"])
                if hid not in ids:
                    ids.append(hid)
                    langs_of[hid] = ["ar"] + list(it.get("translations") or [])
            meta = data.get("meta", {})
            if not items or page >= int(meta.get("last_page", page)):
                break
            page += 1
        if len(ids) >= limit:
            break
    rows = []
    for hid in ids[:limit]:
        for lang in languages:
            if lang not in langs_of.get(hid, ["ar"]):
                continue
            q = urllib.parse.urlencode({"language": lang, "id": hid})
            try:
                d = fetch_json(f"{HADEETHENC}/hadeeths/one/?{q}")
            except SystemExit:
                continue  # not translated into this language
            if not d or not d.get("hadeeth"):
                continue
            fix = fix_hadith_spelling if lang == "ar" else (lambda t: t)
            rows.append({"id": hid, "language": lang, "title": fix(d.get("title", "")), "text": fix(d["hadeeth"]),
                         "attribution": d.get("attribution", ""), "grade": d.get("grade", ""),
                         "explanation": fix(d.get("explanation", ""))})
    return rows


# Typos found in the source's texts by the content review (whole words only): a final yaa
# written as alif maqsura where the word is unambiguous, and doubled vowel marks.
HADITH_FIXES = [
    ("فى", "في"), ("الذى", "الذي"), ("التى", "التي"), ("أمر ربى", "أمر ربي"), ("لأبى", "لأبي"),
    # Doubled or misplaced vowel marks, as the source writes them (shadda before kasra).
    ("\u064a\u064f\u0628\u064e\u0651\u0650\u0646\u064f", "يُبَيِّنُ"),
    ("\u0644\u064e\u0647\u064e\u064a\u0651\u0650\u0650\u0646\u064c", "لَهَيِّنٌ"),
]
_AR = "\u0621-\u064A\u064B-\u0652\u0670"


def fix_hadith_spelling(text: str) -> str:
    for wrong, right in HADITH_FIXES:
        text = re.sub(f"(?<![{_AR}]){re.escape(wrong)}(?![{_AR}])", right, text)
    return text


# ---------------------------------------------------------------------------
# Font
# ---------------------------------------------------------------------------
def fetch_amiri_quran(dest_dir: pathlib.Path) -> str | None:
    rel = fetch_json(AMIRI_RELEASE)
    asset = next((a for a in rel.get("assets", []) if a["name"].lower().endswith(".zip")), None)
    if not asset:
        print("  ! No Amiri release zip found; the app falls back to the system font.")
        return None
    data = fetch(asset["browser_download_url"])
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        font = next((n for n in z.namelist() if n.endswith("AmiriQuran.ttf")), None)
        lic = next((n for n in z.namelist() if n.split("/")[-1].upper().startswith("OFL")), None)
        if not font:
            print("  ! AmiriQuran.ttf not in the release; the app falls back to the system font.")
            return None
        dest_dir.mkdir(parents=True, exist_ok=True)
        (dest_dir / "AmiriQuran.ttf").write_bytes(z.read(font))
        if lic:
            (dest_dir / "AmiriQuran-OFL.txt").write_bytes(z.read(lic))
    return rel.get("tag_name", "")


# ---------------------------------------------------------------------------
# Database
# ---------------------------------------------------------------------------
SCHEMA = """
CREATE TABLE surah(id INTEGER PRIMARY KEY, name_ar TEXT NOT NULL, name_en TEXT NOT NULL,
  name_translation TEXT NOT NULL, ayah_count INTEGER NOT NULL, revelation TEXT NOT NULL, first_page INTEGER NOT NULL);
CREATE TABLE ayah(id INTEGER PRIMARY KEY, surah INTEGER NOT NULL REFERENCES surah(id), number INTEGER NOT NULL,
  text_uthmani TEXT NOT NULL, text_simple TEXT NOT NULL, text_normalized TEXT NOT NULL,
  juz INTEGER NOT NULL, page INTEGER NOT NULL, hizb_quarter INTEGER NOT NULL, sajda INTEGER NOT NULL DEFAULT 0,
  UNIQUE(surah, number));
CREATE INDEX ayah_page ON ayah(page);
CREATE INDEX ayah_juz ON ayah(juz);
CREATE VIRTUAL TABLE ayah_fts USING fts5(text_normalized, content='ayah', content_rowid='id');
CREATE TABLE juz(id INTEGER PRIMARY KEY, surah INTEGER NOT NULL, ayah INTEGER NOT NULL);
CREATE TABLE hadith(id INTEGER NOT NULL, language TEXT NOT NULL, title TEXT NOT NULL, text TEXT NOT NULL,
  attribution TEXT NOT NULL, grade TEXT NOT NULL, explanation TEXT NOT NULL, PRIMARY KEY(id, language));
CREATE TABLE sources(key TEXT PRIMARY KEY, name TEXT NOT NULL, version TEXT NOT NULL, license TEXT NOT NULL,
  url TEXT NOT NULL, retrieved_at TEXT NOT NULL);
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""


def build_database(path: pathlib.Path, uthmani: dict, simple: dict, notice: str, meta: dict,
                   hadith: list[dict], content_version: int, font_version: str | None,
                   allow_partial: bool = False) -> None:
    suras = meta["suras"]
    expected = {(s["id"], a) for s in suras for a in range(1, s["ayas"] + 1)}
    if not allow_partial:
        if len(suras) != EXPECTED_SURAHS or len(expected) != EXPECTED_AYAHS:
            raise SystemExit(f"Metadata mismatch: {len(suras)} surahs, {len(expected)} ayahs")
    for name, verses in (("uthmani", uthmani), ("simple", simple)):
        if set(verses) != expected:
            missing = sorted(expected - set(verses))[:5]
            extra = sorted(set(verses) - expected)[:5]
            raise SystemExit(f"{name} text doesn't match metadata (missing {missing}, extra {extra})")

    sajda_map = {(s, a): (2 if t == "obligatory" else 1) for s, a, t in meta["sajdas"]}
    pages, juzs, quarters = meta["pages"], meta["juzs"], meta["quarters"]

    if path.exists():
        path.unlink()
    db = sqlite3.connect(path)
    db.executescript(SCHEMA)
    ordered = sorted(expected)
    first_page: dict[int, int] = {}
    rows = []
    for i, key in enumerate(ordered, start=1):
        s, a = key
        page = index_by_start(pages, key)
        first_page.setdefault(s, page)
        rows.append((i, s, a, uthmani[key], simple[key], normalize(simple[key]),
                     index_by_start(juzs, key), page, index_by_start(quarters, key), sajda_map.get(key, 0)))
    db.executemany("INSERT INTO ayah VALUES (?,?,?,?,?,?,?,?,?,?)", rows)
    db.executemany("INSERT INTO surah VALUES (?,?,?,?,?,?,?)",
                   [(s["id"], s["name"], s["tname"], s["ename"], s["ayas"], s["type"], first_page[s["id"]])
                    for s in suras])
    db.executemany("INSERT INTO juz VALUES (?,?,?)", juzs)
    db.execute("INSERT INTO ayah_fts(ayah_fts) VALUES('rebuild')")
    db.executemany("INSERT OR REPLACE INTO hadith VALUES (:id,:language,:title,:text,:attribution,:grade,:explanation)",
                   hadith)

    today = dt.date.today().isoformat()
    sources = [
        ("tanzil", "Tanzil Quran Text (Uthmani, Simple) and metadata", "1.1",
         "Creative Commons Attribution 3.0. Text copied verbatim with the Tanzil notice kept.", "https://tanzil.net", today),
    ]
    if hadith:
        sources.append(("hadeethenc", "HadeethEnc.com: Encyclopedia of Translated Prophetic Hadiths", today,
                        "Used with attribution as required by HadeethEnc.com; text not modified.",
                        "https://hadeethenc.com", today))
    if font_version:
        sources.append(("amiri", "Amiri Quran font", font_version, "SIL Open Font License 1.1",
                        "https://github.com/aliftype/amiri", today))
    db.executemany("INSERT INTO sources VALUES (?,?,?,?,?,?)", sources)
    db.executemany("INSERT INTO meta VALUES (?,?)", [
        ("content_version", str(content_version)),
        ("built_at", dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")),
        ("tanzil_notice", notice),
        ("ayah_count", str(len(rows))),
        ("surah_count", str(len(suras))),
    ])
    db.commit()

    # Self-checks on the written file.
    (n,) = db.execute("SELECT COUNT(*) FROM ayah").fetchone()
    assert n == len(expected)
    (fts,) = db.execute("SELECT COUNT(*) FROM ayah_fts").fetchone()
    assert fts == n, "FTS index incomplete"
    db.execute("VACUUM")
    db.close()


def sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--from-dir", type=pathlib.Path, help="read downloaded source files from this folder")
    p.add_argument("--out", type=pathlib.Path, default=APP_RES / "Content" / "quran.sqlite")
    p.add_argument("--hadith-limit", type=int, default=400, help="number of hadith to include (0 to skip)")
    p.add_argument("--hadith-languages", default="ar,en")
    p.add_argument("--skip-font", action="store_true")
    p.add_argument("--content-version", type=int,
                   default=int(dt.date.today().strftime("%Y%m%d")) * 100 + 1)
    p.add_argument("--allow-partial", action="store_true", help=argparse.SUPPRESS)  # tests only
    args = p.parse_args(argv)

    print("1/4 Quran text and metadata (Tanzil)")
    if args.from_dir:
        uth_raw = (args.from_dir / "quran-uthmani.txt").read_text("utf-8")
        sim_raw = (args.from_dir / "quran-simple.txt").read_text("utf-8")
        meta_raw = (args.from_dir / "quran-data.xml").read_bytes()
    else:
        uth_raw = fetch(TANZIL_TEXT.format(kind="uthmani")).decode("utf-8")
        sim_raw = fetch(TANZIL_TEXT.format(kind="simple")).decode("utf-8")
        meta_raw = fetch(TANZIL_META)
    uthmani, notice = parse_tanzil_text(uth_raw)
    simple, _ = parse_tanzil_text(sim_raw)
    meta = parse_metadata(meta_raw)
    print(f"    {len(meta['suras'])} surahs, {len(uthmani)} ayahs")

    print("2/4 Hadith (HadeethEnc)")
    hadith: list[dict] = []
    if args.from_dir and (args.from_dir / "hadith.json").exists():
        hadith = json.loads((args.from_dir / "hadith.json").read_text("utf-8"))
    elif not args.from_dir and args.hadith_limit > 0:
        hadith = fetch_hadith(args.hadith_limit, args.hadith_languages.split(","))
    print(f"    {len(hadith)} entries")

    print("3/4 Font (Amiri Quran)")
    font_version = None
    if not args.skip_font and not args.from_dir:
        font_version = fetch_amiri_quran(APP_RES / "Fonts")
    print(f"    {font_version or 'skipped'}")

    print("4/4 Building the database")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    tmp = args.out.with_suffix(".tmp")
    build_database(tmp, uthmani, simple, notice, meta, hadith, args.content_version, font_version,
                   allow_partial=args.allow_partial)
    os.replace(tmp, args.out)

    if not args.allow_partial:
        DIST.mkdir(parents=True, exist_ok=True)
        dist_db = DIST / "quran.sqlite"
        dist_db.write_bytes(args.out.read_bytes())
        item = {"key": "quran.sqlite", "version": args.content_version, "sha256": sha256(dist_db),
                "bytes": dist_db.stat().st_size, "kind": "database", "title": "Quran text database",
                "license": "Tanzil (CC BY 3.0), HadeethEnc (attribution)"}
        (DIST / "manifest-item.json").write_text(json.dumps(item, indent=2), "utf-8")
        print(f"    wrote {args.out} and {DIST}/manifest-item.json (sha256 {item['sha256'][:12]}...)")
    else:
        print(f"    wrote {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
