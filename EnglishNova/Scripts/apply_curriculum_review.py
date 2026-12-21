#!/usr/bin/env python3
"""Apply the item-by-item curriculum review, with safety checks on every fix.

Input: a folder of per-lesson review JSON files (from the server's developer
review route). Each fix is checked before it is accepted; anything that would
break an exercise is skipped and listed in the report for a human decision.
Punctuation-only answer variants are ignored: grading already ignores case
and punctuation (StringSimilarity.normalized).

Usage: apply_curriculum_review.py REVIEW_DIR [--report FILE] [--dry-run]
"""
from __future__ import annotations

import argparse
import json
import random
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CURRICULUM = ROOT / "EnglishNova" / "Resources" / "Curriculum" / "curriculum.json"
ARABIC = re.compile(r"[\u0600-\u06FF]")
TEXT_FIELDS = {"promptAr", "promptEn", "explanationAr", "speechText", "answer", "example", "exampleArabic",
               "english", "arabic", "partOfSpeech", "phonetic", "accessibilityHint"}
LIST_FIELDS = {"choices", "acceptableAnswers", "tokens"}


def norm(text: str) -> str:
    text = text.lower().replace("’", "'")
    text = re.sub(r"[^\w\s]", " ", text)
    return " ".join(text.split())


def token_norm(text: str) -> list[str]:
    return sorted(norm(text).split())


def validate(item: dict, field: str, value, pending: dict) -> str | None:
    """Return why a fix is unsafe, or None when it can be applied."""
    kind = item.get("type")
    if field in TEXT_FIELDS:
        if not isinstance(value, str) or not value.strip():
            return "empty or not text"
        if field in {"promptEn", "speechText", "answer", "example", "english"} and ARABIC.search(value) \
                and kind not in {"multipleChoice"}:
            return "Arabic text in an English field"
        if field in {"exampleArabic", "arabic"} and not ARABIC.search(value):
            return "Arabic field without Arabic"
    if field in LIST_FIELDS:
        if not isinstance(value, list) or not value or not all(isinstance(x, str) and x.strip() for x in value):
            return "not a list of text"
    answer = pending.get("answer", item.get("answer", ""))
    if field == "choices":
        if answer not in value:
            return "answer missing from new choices"
        if len({norm(x) for x in value}) != len(value) or len(value) < 3:
            return "duplicate or too few choices"
        if len({bool(ARABIC.search(x)) for x in value}) > 1:
            return "mixed-language choices"
    if field == "answer" and item.get("choices") and "choices" not in pending:
        if value not in item["choices"]:
            return "new answer is not one of the choices"
    if field == "tokens":
        if token_norm(" ".join(value)) != token_norm(answer):
            return "tokens do not build the answer"
        if [norm(x) for x in value] == norm(answer).split():
            return "tokens still in order"
    if field == "acceptableAnswers" and ARABIC.search(" ".join(value)) and not ARABIC.search(answer):
        return "Arabic in English answers"
    return None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("review_dir", type=Path)
    parser.add_argument("--report", type=Path, default=ROOT / "Docs" / "CurriculumReview" / "AI_REVIEW_APPLIED.json")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    data = json.loads(CURRICULUM.read_text(encoding="utf-8"))
    lessons, items = {}, {}
    for level in data["levels"]:
        for unit in level["units"]:
            for lesson in unit["lessons"]:
                lessons[lesson["id"]] = lesson
                for entry in lesson["exercises"] + lesson["vocabulary"]:
                    items[entry["id"]] = entry

    applied, skipped, ignored, changed_arabic = [], [], 0, []
    for path in sorted(args.review_dir.glob("*.json")):
        review = json.loads(path.read_text(encoding="utf-8"))
        lesson = lessons.get(review.get("lessonId"))
        if lesson is None:
            continue
        # Lesson-level fixes.
        arabic = review.get("modelSentenceArabic")
        if isinstance(arabic, str) and ARABIC.search(arabic) and arabic.strip() != lesson.get("modelSentenceArabic"):
            applied.append({"id": lesson["id"], "field": "modelSentenceArabic", "old": lesson.get("modelSentenceArabic"),
                            "new": arabic.strip(), "why": "missing or wrong translation"})
            lesson["modelSentenceArabic"] = arabic.strip()
        for vocab_id, ipa in (review.get("phonetics") or {}).items():
            word = items.get(vocab_id)
            if word is not None and "english" in word and isinstance(ipa, str) and ipa.strip().startswith("/"):
                if word.get("phonetic") != ipa.strip():
                    applied.append({"id": vocab_id, "field": "phonetic", "old": word.get("phonetic"), "new": ipa.strip(),
                                    "why": "missing or corrected pronunciation"})
                    word["phonetic"] = ipa.strip()

        # Item fixes: group by item so related fields (answer + choices) are checked together.
        by_item: dict[str, list[dict]] = {}
        for issue in review.get("issues") or []:
            by_item.setdefault(str(issue.get("id")), []).append(issue)
        for item_id, issues in by_item.items():
            item = items.get(item_id)
            if item is None:
                if item_id == lesson["id"]:
                    for issue in issues:
                        if issue.get("field") == "modelSentenceArabic" and isinstance(issue.get("fix"), str):
                            lesson["modelSentenceArabic"] = issue["fix"]
                            applied.append({"id": item_id, "field": "modelSentenceArabic", "new": issue["fix"],
                                            "why": issue.get("problemAr")})
                continue
            pending = {i["field"]: i.get("fix") for i in issues if i.get("fix") is not None and i.get("field")}
            for issue in issues:
                field, fix = issue.get("field"), issue.get("fix")
                record = {"id": item_id, "lesson": lesson["id"], "field": field, "severity": issue.get("severity"),
                          "why": issue.get("problemAr")}
                if fix is None:
                    skipped.append({**record, "reason": "no ready fix (needs a human decision)"})
                    continue
                if field == "acceptableAnswers" and isinstance(fix, list):
                    old = {norm(x) for x in (item.get("acceptableAnswers") or []) + [item.get("answer", "")]}
                    if {norm(x) for x in fix} <= old:
                        ignored += 1
                        continue
                    fix = list(dict.fromkeys((item.get("acceptableAnswers") or []) + fix))
                if field not in TEXT_FIELDS | LIST_FIELDS:
                    skipped.append({**record, "reason": f"unknown field {field}"})
                    continue
                problem = validate(item, field, fix, pending)
                if problem:
                    skipped.append({**record, "reason": problem, "fix": fix})
                    continue
                applied.append({**record, "old": item.get(field), "new": fix})
                if isinstance(item.get(field), str) and ARABIC.search(item.get(field) or "") and field in {"promptAr", "explanationAr", "accessibilityHint"}:
                    changed_arabic.append(fix)
                item[field] = fix
                if field == "answer" and item.get("type") == "listenAndChoose":
                    item["speechText"] = fix

    # Word-order items that are still shown in order get a fresh shuffle.
    rng = random.Random(2026)
    for item in items.values():
        tokens = item.get("tokens")
        if item.get("type") == "arrangeWords" and tokens and len(tokens) > 1:
            if [norm(t) for t in tokens] == norm(item.get("answer", "")).split():
                shuffled = tokens[:]
                while shuffled == tokens:
                    rng.shuffle(shuffled)
                applied.append({"id": item["id"], "field": "tokens", "old": tokens, "new": shuffled,
                                "why": "words were already in the correct order"})
                item["tokens"] = shuffled

    report = {"applied": len(applied), "skipped": len(skipped), "punctuationOnlyIgnored": ignored,
              "changedArabicInstructions": changed_arabic, "appliedItems": applied, "skippedItems": skipped}
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    if not args.dry_run:
        CURRICULUM.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if not isinstance(v, list)}, ensure_ascii=False))
    print("changed Arabic instructions:", len(changed_arabic))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
