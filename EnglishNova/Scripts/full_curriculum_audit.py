#!/usr/bin/env python3
"""Deterministic audit of EVERY lesson, exercise and vocabulary entry.

No sampling: each item is checked against structural, linguistic-shape and
accessibility rules. Writes a JSON report and prints a summary. Exit code 1
when any error-level finding exists (warnings never fail the build).
"""
from __future__ import annotations

import argparse
import collections
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CURRICULUM = ROOT / "EnglishNova" / "Resources" / "Curriculum" / "curriculum.json"

ARABIC = re.compile(r"[\u0600-\u06FF]")
LATIN_WORD = re.compile(r"[A-Za-z]{2,}")
# Items that only make sense with sight (a picture or a screen position).
# Colour words are ordinary vocabulary and are not flagged.
VISUAL_ONLY = re.compile(r"(في الصورة|الصورة التالية|الصورة أعلاه|انظر إلى الصورة|look at the picture|in the picture|the image below|shown above|on the left of the screen|on the right of the screen)", re.I)
ENGLISH_FIRST_LEVELS = ("a2", "b1", "b2", "c1")
VALID_POS = {"noun", "verb", "adjective", "adverb", "pronoun", "preposition", "conjunction", "interjection",
             "determiner", "article", "phrase", "phrasal verb", "expression", "number", "modal", "auxiliary",
             "idiom", "collocation", "noun phrase", "verb phrase", "possessive", "question word", "particle",
             "question phrase", "future phrase", "time", "time phrase", "modal verb", "adjective phrase",
             "adverbial phrase", "preposition phrase", "prepositional phrase", "legal phrase", "conjunction phrase"}


def norm(text: str) -> str:
    text = text.lower().replace("’", "'").replace("‘", "'")
    text = re.sub(r"[^\w'\s-]", " ", text)
    text = re.sub(r"(?<!\w)-|-(?!\w)", " ", text)
    return " ".join(text.split())


class Audit:
    def __init__(self) -> None:
        self.findings: list[dict] = []
        self.counts = collections.Counter()

    def add(self, level: str, code: str, where: str, detail: str) -> None:
        self.findings.append({"level": level, "code": code, "where": where, "detail": detail})
        self.counts[(level, code)] += 1


def audit(data: dict) -> Audit:
    a = Audit()
    exercise_ids: dict[str, str] = {}
    vocab_ids: dict[str, str] = {}
    word_first_lesson: dict[str, str] = {}
    lesson_ids = set()
    totals = collections.Counter()

    for level in data["levels"]:
        for unit in level["units"]:
            for lesson in unit["lessons"]:
                lid = lesson["id"]
                totals["lessons"] += 1
                if lid in lesson_ids:
                    a.add("error", "duplicate_lesson_id", lid, lid)
                lesson_ids.add(lid)
                for field in ("titleAr", "objectiveAr", "modelSentenceArabic"):
                    if not ARABIC.search(str(lesson.get(field) or "")):
                        a.add("error", "missing_arabic", f"{lid}.{field}", str(lesson.get(field))[:80])
                for field in ("titleEn", "modelSentence"):
                    value = str(lesson.get(field) or "")
                    if not value or ARABIC.search(value):
                        a.add("error", "bad_english_field", f"{lid}.{field}", value[:80])

                for vocab in lesson.get("vocabulary") or []:
                    totals["vocabulary"] += 1
                    vid = vocab.get("id", "")
                    where = f"{lid}/vocab/{vid}"
                    if vid in vocab_ids:
                        a.add("error", "duplicate_vocab_id", where, vocab_ids[vid])
                    vocab_ids[vid] = lid
                    english = str(vocab.get("english") or "").strip()
                    if not english or ARABIC.search(english):
                        a.add("error", "bad_vocab_english", where, english)
                    if not ARABIC.search(str(vocab.get("arabic") or "")):
                        a.add("error", "bad_vocab_arabic", where, str(vocab.get("arabic")))
                    example = str(vocab.get("example") or "")
                    if not example or ARABIC.search(example):
                        a.add("error", "bad_vocab_example", where, example[:80])
                    elif english:
                        words = [w for w in norm(english).split(" ") if w not in {"be", "to", "a", "an", "the", "sb", "sth", "someone", "something"}]
                        sentence = norm(example)
                        if words and not any(w[:3] in sentence for w in words):
                            a.add("warning", "example_missing_word", where, f"{english} | {example}")
                    if not ARABIC.search(str(vocab.get("exampleArabic") or "")):
                        a.add("error", "missing_example_arabic", where, str(vocab.get("exampleArabic"))[:80])
                    pos = str(vocab.get("partOfSpeech") or "").strip().lower()
                    if pos and pos not in VALID_POS:
                        a.add("warning", "unusual_part_of_speech", where, pos)
                    if not str(vocab.get("phonetic") or "").strip():
                        a.add("warning", "missing_phonetic", where, english)
                    key = norm(english)
                    if key in word_first_lesson and word_first_lesson[key] != lid:
                        a.add("info", "word_reintroduced", where, f"{english} first in {word_first_lesson[key]}")
                    word_first_lesson.setdefault(key, lid)

                for exercise in lesson.get("exercises") or []:
                    totals["exercises"] += 1
                    check_exercise(a, lid, exercise, exercise_ids)

    a.totals = totals  # type: ignore[attr-defined]
    return a


def check_exercise(a: Audit, lid: str, e: dict, ids: dict[str, str]) -> None:
    eid = str(e.get("id") or "")
    where = f"{lid}/{eid}"
    kind = e.get("type")
    if not eid:
        a.add("error", "missing_exercise_id", where, kind or "")
    elif eid in ids:
        a.add("error", "duplicate_exercise_id", where, ids[eid])
    ids[eid] = lid

    prompt = str(e.get("promptAr") or "")
    answer = str(e.get("answer") or "").strip()
    choices = e.get("choices") or []
    speech = str(e.get("speechText") or "").strip()
    accepted = e.get("acceptableAnswers") or []

    if not ARABIC.search(prompt):
        # By design (Scripts/expand_curriculum.py) A2 and above move to English
        # instructions gradually; the app can show Arabic instructions instead.
        level = lid.split("-")[0]
        a.add("info" if level in ENGLISH_FIRST_LEVELS else "error", "english_instruction", where, prompt[:80])
    if not answer:
        a.add("error", "empty_answer", where, kind or "")
    if not str(e.get("accessibilityHint") or "").strip():
        a.add("warning", "missing_accessibility_hint", where, kind or "")
    if not str(e.get("explanationAr") or "").strip():
        a.add("warning", "missing_explanation", where, kind or "")
    for text in (prompt, str(e.get("explanationAr") or ""), str(e.get("promptEn") or "")):
        if VISUAL_ONLY.search(text):
            a.add("error", "depends_on_sight_without_description", where, text[:100])

    if kind in {"multipleChoice", "listenAndChoose"}:
        if len(choices) < 3:
            a.add("error", "too_few_choices", where, str(choices))
        normalized = [norm(str(c)) for c in choices]
        if len(set(normalized)) != len(normalized):
            a.add("error", "duplicate_choices", where, str(choices))
        if answer not in choices:
            a.add("error", "answer_not_in_choices", where, f"{answer} | {choices}")
        script_arabic = [bool(ARABIC.search(str(c))) for c in choices]
        if len(set(script_arabic)) > 1:
            a.add("error", "mixed_language_choices", where, str(choices))
        if any(not str(c).strip() for c in choices):
            a.add("error", "empty_choice", where, str(choices))
    if kind == "listenAndChoose":
        if not speech:
            a.add("error", "listen_without_audio_text", where, answer)
        elif norm(speech) != norm(answer) and norm(answer) not in norm(speech):
            a.add("warning", "audio_differs_from_answer", where, f"{speech} | {answer}")
    if kind in {"flashcard", "speak", "explanation"} and not speech:
        a.add("error", "missing_speech_text", where, answer)
    if kind == "arrangeWords":
        tokens = e.get("tokens") or []
        if sorted(norm(t) for t in tokens if norm(t)) != sorted(norm(answer).split()):
            a.add("error", "tokens_do_not_build_answer", where, f"{tokens} | {answer}")
        if len(tokens) < 2:
            a.add("error", "too_few_tokens", where, str(tokens))
        elif [norm(t) for t in tokens] == norm(answer).split():
            a.add("warning", "tokens_already_in_order", where, str(tokens))
    if kind in {"translation", "speak", "arrangeWords"}:
        if ARABIC.search(answer):
            a.add("error", "english_answer_contains_arabic", where, answer)
        if accepted and norm(answer) not in {norm(x) for x in accepted}:
            a.add("warning", "answer_not_in_acceptable", where, f"{answer} | {accepted}")
    if kind == "multipleChoice" and "ما معنى" in prompt:
        if not ARABIC.search(answer):
            a.add("error", "meaning_answer_not_arabic", where, answer)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", type=Path, default=ROOT / "Docs" / "CurriculumReview" / "FULL_AUDIT.json")
    args = parser.parse_args()
    data = json.loads(CURRICULUM.read_text(encoding="utf-8"))
    result = audit(data)
    errors = [f for f in result.findings if f["level"] == "error"]
    summary = {
        "totals": dict(result.totals),  # type: ignore[attr-defined]
        "byCode": {f"{level}:{code}": n for (level, code), n in sorted(result.counts.items())},
        "errors": len(errors),
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps({"summary": summary, "findings": result.findings}, ensure_ascii=False, indent=1),
                           encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
