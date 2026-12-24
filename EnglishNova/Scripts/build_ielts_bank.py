#!/usr/bin/env python3
"""Builds EnglishNova/Resources/IELTS/ielts_bank.json from the reviewed sources in Scripts/ielts_bank/.

Sources (original material written for EnglishNova, never copied from IELTS papers):
  units/L-*.json   listening parts: speaker lines with a voice each, and 10 questions
  units/R-*.json   academic reading passages and their questions
  speaking.json    complete Speaking sets (Part 1 questions, Part 2 cue card, Part 3 discussion)
  writing.json     extra Academic Writing tasks (Task 1 data given fully in words)

Every unit was written, solved by an independent pass without the key, then audited by a
second model; only items both agree on (or that were rewritten after review) are included.

  python3 Scripts/build_ielts_bank.py          rebuild the bank
  python3 Scripts/build_ielts_bank.py --check  fail if the sources are invalid or the bank is stale
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "Scripts" / "ielts_bank"
OUT = ROOT / "EnglishNova" / "Resources" / "IELTS" / "ielts_bank.json"
VOICES = {"us-female", "us-male", "uk-female", "uk-male", "young-female", "young-male", "narrator"}
TYPES = {"mcq", "tfng", "ynng", "heading", "gap", "match"}
FIXED = {"tfng": ["True", "False", "Not Given"], "ynng": ["Yes", "No", "Not Given"]}
ARABIC = re.compile(r"[\u0600-\u06FF]")
errors: list[str] = []


def fail(message: str) -> None:
    errors.append(message)


def norm(value: str) -> str:
    value = str(value or "").lower().replace("’", "'").replace("£", "").replace("$", "")
    value = re.sub(r"[^\w\s':.%-]", "", value)
    words = [w for w in value.split() if w not in {"the", "a", "an"}]
    return " ".join(words).strip(" .")


def question(unit_id: str, raw: dict, text: str) -> dict:
    q = {
        "id": raw["id"],
        "type": raw["type"],
        "prompt": " ".join(str(raw["prompt"]).split()),
        "choices": list(raw.get("choices") or []),
        "answer": str(raw["answer"]).strip(),
        "acceptable": sorted({str(a).strip() for a in raw.get("acceptable") or [] if str(a).strip()}),
        "wordLimit": raw.get("wordLimit"),
        "explanationAr": " ".join(str(raw.get("explanationAr") or "").split()),
    }
    where = f"{unit_id}/{q['id']}"
    if q["type"] not in TYPES:
        fail(f"{where}: unknown type {q['type']}")
    if ARABIC.search(q["prompt"] + q["answer"] + " ".join(q["choices"])):
        fail(f"{where}: Arabic in an English field")
    if not q["explanationAr"] or not ARABIC.search(q["explanationAr"]):
        fail(f"{where}: missing Arabic explanation")
    if q["type"] == "gap":
        q["choices"] = []
        if "__" not in q["prompt"]:
            fail(f"{where}: completion item without a gap")
        if not q["wordLimit"]:
            fail(f"{where}: completion item without a word limit")
        if q["wordLimit"] and "ONE WORD" in q["wordLimit"].upper() and "NUMBER" not in q["wordLimit"].upper() \
                and len(q["answer"].split()) > 1:
            fail(f"{where}: answer breaks the word limit")
        options = [q["answer"]] + q["acceptable"]
        if not any(norm(o) and norm(o) in norm(text) for o in options) and not re.search(r"\d", q["answer"]):
            fail(f"{where}: completion answer not found in the text")
        q["acceptable"] = [a for a in q["acceptable"] if norm(a) != norm(q["answer"])]
    else:
        q["acceptable"], q["wordLimit"] = [], None
        if q["type"] in FIXED and q["choices"] != FIXED[q["type"]]:
            fail(f"{where}: {q['type']} must offer {FIXED[q['type']]}")
        if len(q["choices"]) < 3 or len(set(q["choices"])) != len(q["choices"]):
            fail(f"{where}: needs 3+ distinct choices")
        if q["answer"] not in q["choices"]:
            fail(f"{where}: the answer is not one of the choices")
    return q


def unit(path: Path) -> dict:
    raw = json.loads(path.read_text(encoding="utf-8"))
    section = "listening" if raw["kind"] == "listening" else "reading"
    lines = []
    if section == "listening":
        for line in raw.get("lines") or []:
            text = " ".join(str(line["text"]).split())
            if line.get("voice") not in VOICES:
                fail(f"{raw['id']}: unknown voice {line.get('voice')}")
            if len(text) > 300:
                fail(f"{raw['id']}: a line is longer than the voice server accepts")
            lines.append({"speaker": line["speaker"], "voice": line["voice"], "text": text})
        if len(lines) < 8:
            fail(f"{raw['id']}: recording too short")
        source = "\n".join(f"{l['speaker']}: {l['text']}" for l in lines)
    else:
        source = str(raw["passage"]).strip()
        if len(source.split()) < 600:
            fail(f"{raw['id']}: passage too short")
    questions = [question(raw["id"], q, source) for q in raw["questions"]]
    return {
        "id": raw["id"], "section": section, "set": raw["set"], "part": int(raw.get("part") or 1),
        "title": raw["title"], "titleAr": raw["titleAr"], "contextAr": raw["contextAr"],
        "instructionsAr": raw.get("instructionsAr") or "",
        "sourceText": source, "recommendedMinutes": 10 if section == "listening" else 20,
        "lines": lines or None, "questions": questions,
    }


def build() -> dict:
    modules = [unit(p) for p in sorted((SRC / "units").glob("*.json"))]
    ids = [q["id"] for m in modules for q in m["questions"]] + [m["id"] for m in modules]
    if len(ids) != len(set(ids)):
        fail("duplicate ids in the bank")
    for section, parts, size in (("listening", 4, 40), ("reading", 3, 40)):
        for test in sorted({m["set"] for m in modules if m["section"] == section and m["set"].startswith("mock")}):
            mock = [m for m in modules if m["section"] == section and m["set"] == test]
            if sorted(m["part"] for m in mock) != list(range(1, parts + 1)):
                fail(f"{test} {section}: needs parts 1-{parts}")
            if sum(len(m["questions"]) for m in mock) != size:
                fail(f"{test} {section}: has {sum(len(m['questions']) for m in mock)} questions, needs {size}")
    speaking = json.loads((SRC / "speaking.json").read_text(encoding="utf-8"))["sets"]
    for s in speaking:
        if len(s["part1"]) < 3 or len(s["part3"]) < 3 or len(s["cueCard"]["points"]) < 3:
            fail(f"{s['id']}: incomplete Speaking set")
        s.setdefault("tipsAr", [])
    writing = json.loads((SRC / "writing.json").read_text(encoding="utf-8"))["tasks"]
    for t in writing:
        if t["type"] not in {"academicTask1", "task2"}:
            fail(f"{t['id']}: unknown writing type")
        if t["type"] == "academicTask1" and not t.get("accessibleSourceDescription"):
            fail(f"{t['id']}: Task 1 needs the data in words")
    return {"version": 1, "modules": modules, "speaking": speaking, "writing": writing}


def main() -> None:
    bank = build()
    text = json.dumps(bank, ensure_ascii=False, indent=1) + "\n"
    if errors:
        print("IELTS bank: FAILED")
        for e in errors[:80]:
            print("-", e)
        sys.exit(1)
    counts = {s: sum(len(m["questions"]) for m in bank["modules"] if m["section"] == s) for s in ("listening", "reading")}
    summary = f"{len(bank['modules'])} units, {counts}, {len(bank['speaking'])} speaking sets, {len(bank['writing'])} writing tasks"
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print("IELTS bank is out of date: run Scripts/build_ielts_bank.py")
            sys.exit(1)
        print("IELTS bank: OK,", summary)
        return
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text, encoding="utf-8")
    print("IELTS bank written:", summary)


if __name__ == "__main__":
    main()
