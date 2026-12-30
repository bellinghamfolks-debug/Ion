#!/usr/bin/env python3
"""Realistic lesson minutes from the lesson's own content.

Mirrors EnglishNova/Data/Local/LessonDuration.swift (the app also adapts the
estimate to each learner's measured pace). Run directly to rewrite
estimatedMinutes for every lesson in the curriculum.
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CURRICULUM = ROOT / "EnglishNova" / "Resources" / "Curriculum" / "curriculum.json"
GRADED_EXCLUDED = {"explanation", "flashcard"}
# Practice items the app adds at run time (ExerciseSynthesizer): matching,
# true/false, listen-and-type, dictation, four spoken items and a sentence to
# understand, when the lesson has enough words; then guided translation by level.
SYNTHESIZED_SECONDS = 32 + 8 + 16 + 38 + 4 * 24 + 14
SYNTHESIZED_GRADED = 9
GUIDED_TRANSLATIONS = {"a2": 1, "b1": 1, "b2": 2, "c1": 2}


def exercise_seconds(e: dict) -> float:
    kind = e.get("type")
    read = len(e.get("promptAr") or "") + len(e.get("promptEn") or "")
    words = len(str(e.get("answer") or "").split())
    if kind == "explanation":
        return min(100, 12 + len(e.get("explanationAr") or "") / 24)
    return {
        "flashcard": 11,
        "multipleChoice": 8 + min(14, read / 35),
        "listenAndChoose": 10,
        "trueFalse": 8,
        "matchPairs": 32,
        "fillBlank": 14 + min(10, read / 40),
        "arrangeWords": 8 + len(e.get("tokens") or [None] * 4) * 2.4,
        "translation": 14 + words * 3.2,
        "listenType": 16,
        "dictation": 12 + words * 3.2,
        "speak": 18 + words * 0.8,
    }.get(kind, 12)


def lesson_minutes(lesson: dict) -> int:
    exercises = lesson.get("exercises") or []
    seconds = sum(exercise_seconds(e) for e in exercises)
    graded = sum(1 for e in exercises if e.get("type") not in GRADED_EXCLUDED)
    if len(lesson.get("vocabulary") or []) >= 3:
        translations = GUIDED_TRANSLATIONS.get(str(lesson.get("id"))[:2], 0)
        seconds += SYNTHESIZED_SECONDS + translations * 20
        graded += SYNTHESIZED_GRADED + translations
    seconds += graded * 0.12 * 12
    return max(2, round(seconds / 60))


def main() -> None:
    data = json.loads(CURRICULUM.read_text(encoding="utf-8"))
    values = []
    for level in data["levels"]:
        for unit in level["units"]:
            for lesson in unit["lessons"]:
                lesson["estimatedMinutes"] = lesson_minutes(lesson)
                values.append(lesson["estimatedMinutes"])
    CURRICULUM.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"lessons: {len(values)}, minutes min {min(values)} / avg {sum(values) / len(values):.1f} / max {max(values)}")


if __name__ == "__main__":
    main()
