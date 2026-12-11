#!/usr/bin/env python3
"""Turn a built quran.sqlite into SQL that fills the assistant's reference tables in D1.

The assistant only cites ayat and hadith that exist in these tables, so load them from the
same database the app ships (content/dist/quran.sqlite built by content/build_content.py).

    python3 backend/tools/seed_reference.py content/dist/quran.sqlite backend/dist/seed
    npx wrangler d1 execute mihrab --remote --file backend/dist/seed/01_ayah.sql
    npx wrangler d1 execute mihrab --remote --file backend/dist/seed/02_hadith.sql
    npx wrangler d1 execute mihrab --remote --file backend/dist/seed/03_fts.sql

Each run replaces the previous rows, so it is safe to repeat after a content update.
"""
from __future__ import annotations

import argparse
import pathlib
import sqlite3
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "content"))
from build_content import normalize  # noqa: E402  (same normalizer the app and server use)

MAX_STATEMENT_BYTES = 60_000  # D1 limits a single statement to 100 KB


def q(value) -> str:
    if value is None:
        return "NULL"
    if isinstance(value, int):
        return str(value)
    return "'" + str(value).replace("'", "''") + "'"


def write_inserts(f, head: str, values: list[str]) -> None:
    """Write multi-row INSERTs, keeping every statement under MAX_STATEMENT_BYTES."""
    batch: list[str] = []
    size = len(head.encode())
    for v in values:
        n = len(v.encode()) + 1
        if batch and size + n > MAX_STATEMENT_BYTES:
            f.write(head + ",".join(batch) + ";\n")
            batch, size = [], len(head.encode())
        batch.append(v)
        size += n
    if batch:
        f.write(head + ",".join(batch) + ";\n")


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("database", type=pathlib.Path)
    ap.add_argument("out_dir", type=pathlib.Path)
    args = ap.parse_args(argv)

    con = sqlite3.connect(f"file:{args.database}?mode=ro", uri=True)
    ayat = con.execute(
        "SELECT surah, number, text_uthmani, text_normalized FROM ayah ORDER BY surah, number").fetchall()
    hadith = con.execute(
        "SELECT id, language, title, text, grade, attribution FROM hadith ORDER BY id, language").fetchall()
    con.close()
    if len(ayat) != 6236:
        print(f"Expected 6236 ayat, found {len(ayat)}. Build the database with content/build_content.py first.",
              file=sys.stderr)
        return 1

    args.out_dir.mkdir(parents=True, exist_ok=True)
    with open(args.out_dir / "01_ayah.sql", "w", encoding="utf-8") as f:
        f.write("DELETE FROM ref_ayah;\n")
        write_inserts(f, "INSERT INTO ref_ayah (surah, ayah, text, text_normalized) VALUES ",
                      [f"({s},{a},{q(t)},{q(n)})" for s, a, t, n in ayat])
    with open(args.out_dir / "02_hadith.sql", "w", encoding="utf-8") as f:
        f.write("DELETE FROM ref_hadith;\n")
        write_inserts(
            f, "INSERT INTO ref_hadith (id, language, title, text, text_normalized, grade, attribution) VALUES ",
            [f"({i},{q(lang)},{q(title)},{q(text)},{q(normalize(text))},{q(grade or '')},{q(attr or '')})"
             for i, lang, title, text, grade, attr in hadith])
    with open(args.out_dir / "03_fts.sql", "w", encoding="utf-8") as f:
        f.write("INSERT INTO ref_ayah_fts(ref_ayah_fts) VALUES('rebuild');\n")
    print(f"Wrote {len(ayat)} ayat and {len(hadith)} hadith to {args.out_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
