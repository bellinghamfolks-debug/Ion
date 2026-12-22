#!/usr/bin/env python3
"""Builds Resources/Placement/placement_bank.json from Scripts/placement_bank/*.py and checks every item.

Each source item lists the correct answer first; the builder shuffles the
choices deterministically (by item id) so the answer position is balanced.
Run with --check to verify the committed JSON is up to date without writing.
"""
from __future__ import annotations

import hashlib
import importlib.util
import json
import random
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Scripts" / "placement_bank"
TARGET = ROOT / "EnglishNova" / "Resources" / "Placement" / "placement_bank.json"
LEVELS = ["a0", "a1", "a2", "b1", "b2", "c1"]
SKILLS = {"v": "vocabulary", "g": "grammar", "r": "reading", "l": "listening", "p": "practicalCommunication"}
# How sharply an item separates learners above and below its level.
DISCRIMINATION = {"v": 1.1, "g": 1.25, "r": 1.15, "l": 1.2, "p": 1.1}
ARABIC = re.compile(r"[\u0600-\u06FF]")


def load(level: str) -> list[tuple]:
    spec = importlib.util.spec_from_file_location(level, SOURCE / f"{level}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)  # type: ignore[union-attr]
    return list(module.ITEMS)


OVERRIDES = SOURCE / "overrides.json"


def apply_overrides(items: list[dict], errors: list[str]) -> None:
    """Corrections from the assessment editor's review, keyed by item id (answer listed first in choices)."""
    if not OVERRIDES.exists():
        return
    fixes = json.loads(OVERRIDES.read_text(encoding="utf-8"))
    by_id = {item["id"]: item for item in items}
    for item_id, fix in fixes.items():
        item = by_id.get(item_id)
        if not item:
            errors.append(f"override for unknown item {item_id}")
            continue
        for key in ("prompt", "promptAr", "explanationAr", "speechText"):
            if fix.get(key):
                item[key] = fix[key]
        if fix.get("choices"):
            choices = list(fix["choices"])
            if len(choices) != 4 or len({c.strip().lower() for c in choices}) != 4:
                errors.append(f"{item_id}: override needs four different choices")
                continue
            item["answer"] = choices[0]
            random.Random(int(hashlib.sha256(item_id.encode()).hexdigest(), 16)).shuffle(choices)
            item["choices"] = choices
        if fix.get("level"):
            level = fix["level"].lower()
            if level not in LEVELS:
                errors.append(f"{item_id}: unknown level {fix['level']}")
                continue
            item["level"] = level.upper()
            item["difficulty"] = float(LEVELS.index(level))


def build() -> tuple[list[dict], list[str]]:
    items: list[dict] = []
    errors: list[str] = []
    seen_prompts: dict[str, str] = {}
    for level_index, level in enumerate(LEVELS):
        counters: Counter[str] = Counter()
        for number, raw in enumerate(load(level), 1):
            if len(raw) != 6:
                errors.append(f"{level} item {number}: expected 6 fields")
                continue
            skill, prompt, prompt_ar, choices, explanation, speech = raw
            counters[skill] += 1
            item_id = f"{level}-{skill}{counters[skill]}"
            where = f"{item_id} ({prompt[:40]})"
            if skill not in SKILLS:
                errors.append(f"{where}: unknown skill {skill}")
            if len(choices) != 4 or len({c.strip().lower() for c in choices}) != 4:
                errors.append(f"{where}: needs four different choices")
            if any(not c.strip() for c in choices):
                errors.append(f"{where}: empty choice")
            if skill == "l" and not speech:
                errors.append(f"{where}: listening item without audio text")
            if skill != "l" and speech:
                errors.append(f"{where}: audio on a non-listening item")
            if skill == "l" and speech and choices[0].lower() in prompt.lower():
                errors.append(f"{where}: listening prompt gives away the answer")
            if explanation and not ARABIC.search(explanation):
                # An English quote from the text or audio: say in Arabic where it comes from.
                lead = {"r": "الدليل في النص: ", "l": "قال المتحدث: "}.get(skill, "القاعدة: ")
                explanation = lead + explanation
            if not ARABIC.search(prompt_ar or "") or not ARABIC.search(explanation or ""):
                errors.append(f"{where}: Arabic instruction or explanation missing")
            key = (prompt + "|" + (speech or "")).lower()
            if key in seen_prompts and skill != "l":
                errors.append(f"{where}: duplicate of {seen_prompts[key]}")
            seen_prompts[key] = item_id
            answer = choices[0]
            shuffled = list(choices)
            random.Random(int(hashlib.sha256(item_id.encode()).hexdigest(), 16)).shuffle(shuffled)
            items.append({
                "id": item_id,
                "level": level.upper(),
                "skill": SKILLS.get(skill, skill),
                "prompt": prompt,
                "promptAr": prompt_ar,
                "choices": shuffled,
                "answer": answer,
                "explanationAr": explanation,
                "speechText": speech,
                "discrimination": DISCRIMINATION.get(skill, 1.0),
                "difficulty": float(level_index),
            })
    apply_overrides(items, errors)
    items.sort(key=lambda item: (LEVELS.index(item["level"].lower()), item["id"]))
    return items, errors


def report(items: list[dict]) -> list[str]:
    """Quality signals that are warnings, not errors."""
    notes: list[str] = []
    by_level = Counter(item["level"] for item in items)
    by_skill = Counter((item["level"], item["skill"]) for item in items)
    positions = Counter(item["choices"].index(item["answer"]) for item in items)
    longest = sum(1 for item in items
                  if len(item["answer"]) == max(len(c) for c in item["choices"])
                  and sum(len(c) == len(item["answer"]) for c in item["choices"]) == 1)
    notes.append(f"items: {len(items)} " + ", ".join(f"{k}={v}" for k, v in sorted(by_level.items())))
    notes.append("answer positions: " + ", ".join(f"{k + 1}:{v}" for k, v in sorted(positions.items())))
    notes.append(f"answer is the single longest choice in {longest} items ({longest * 100 // max(1, len(items))}%)")
    thin = [f"{level}/{skill}={count}" for (level, skill), count in sorted(by_skill.items()) if count < 10]
    if thin:
        notes.append("thin cells: " + ", ".join(thin))
    return notes


def main() -> int:
    items, errors = build()
    for line in report(items):
        print(line)
    if errors:
        print("\nERRORS:")
        for line in errors:
            print("-", line)
        return 1
    payload = json.dumps({"version": 2, "items": items}, ensure_ascii=False, indent=1) + "\n"
    if "--check" in sys.argv:
        if not TARGET.exists() or TARGET.read_text(encoding="utf-8") != payload:
            print("placement_bank.json is out of date: run Scripts/build_placement_bank.py")
            return 1
        print("placement bank: PASS")
        return 0
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(payload, encoding="utf-8")
    print(f"wrote {TARGET.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
