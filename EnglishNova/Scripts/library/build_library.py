#!/usr/bin/env python3
"""Turns edited material into the files the app bundles (EnglishNova/Resources/Library/*.json).

    python3 Scripts/library/build_library.py [folder with one sub-folder per kind, Scripts/library/sources by default]

Input files hold {"doc": …, "log": …} (words: {"items": […]}). Nothing is written by this script: it only arranges,
shuffles the choices the same way every time, and leaves out what the rules forbid. Scripts/audit_library.py
then checks the whole set."""
import glob, hashlib, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "EnglishNova/Resources/Library")
LEVELS = ["A1", "A2", "B1", "B2", "C1"]


def shuffled(quiz):
    """Right answers must not sit in one place. Their positions rotate, so every place is used equally."""
    out = []
    for q in quiz:
        rest = sorted((c for c in q["choices"] if c != q["answer"]), key=lambda c: hashlib.sha256((q["q"] + c).encode()).hexdigest())
        place = int(hashlib.sha256((q["q"] + q["answer"]).encode()).hexdigest(), 16) % len(q["choices"])
        out.append({**q, "choices": rest[:place] + [q["answer"]] + rest[place:]})
    return out


def spaced(text):
    """A space where Arabic touches English letters ("وsun"), so a screen reader changes voice cleanly."""
    text = text.replace("\u0627\u064b", "\u064b\u0627")   # one spelling of tanween everywhere
    return re.sub(r"(?<=[\u0600-\u06FF])(?=[A-Za-z])|(?<=[A-Za-z])(?=[\u0600-\u06FF])(?![،؛؟])", " ", text)


def walk(value):
    if isinstance(value, str):
        return spaced(value)
    if isinstance(value, dict):
        return {k: shuffled(v) if k == "quiz" else walk(v) for k, v in value.items()}
    if isinstance(value, list):
        return [walk(v) for v in value]
    return value


def docs(source, kind):
    out = {}
    for path in sorted(glob.glob(os.path.join(source, kind, "*.json"))):
        out[os.path.basename(path)[:-5]] = walk(json.load(open(path, encoding="utf-8"))["doc"])
    return out


def write(name, items):
    with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8") as f:
        json.dump({"items": items}, f, ensure_ascii=False, separators=(",", ":"))
    print(f"{name}: {len(items)}")


def main(source):
    content = json.load(open(os.path.join(source, "plan.json"), encoding="utf-8"))
    os.makedirs(OUT, exist_ok=True)
    order = lambda kind, found: [k for k in content[kind] if k in found]

    pods = docs(source, "podcasts")
    write("podcasts", [{"id": "pod-" + k, "level": content["podcasts"][k]["level"], "area": content["podcasts"][k].get("area"), **pods[k]} for k in order("podcasts", pods)])

    books = docs(source, "books")
    write("books", [{"id": k, "level": content["books"][k]["level"], "title": d["title"], "titleAr": d["titleAr"], "blurbAr": d["blurbAr"],
                     "parts": [{"id": f"{k}-{i + 1}", "level": content["books"][k]["level"], **c} for i, c in enumerate(d["chapters"])]}
                    for k in order("books", books) for d in [books[k]]])

    halves = docs(source, "seasons")
    seasons = []
    for n, meta in content["seasonInfo"].items():
        if f"{n}-1" in halves and f"{n}-2" in halves:
            episodes = halves[f"{n}-1"] + halves[f"{n}-2"]
            seasons.append({"id": n, **meta, "parts": [{"id": f"{n}-e{i + 1}", "level": meta["level"], **e} for i, e in enumerate(episodes)]})
    write("seasons", seasons)

    careers = docs(source, "careers")
    write("careers", [{"id": "career-" + k, "level": content["careers"][k]["level"], "area": k.split("-")[0], **careers[k]} for k in order("careers", careers)])

    found = docs(source, "foundation")
    write("foundation", [{"id": k, **found[k]} for k in order("foundation", found)])
    phrases = docs(source, "phrases")
    seen = set()
    sets = []
    for k in order("phrases", phrases):
        d = phrases[k]
        d["items"] = [x for x in d["items"] if not (x["en"].lower() in seen or seen.add(x["en"].lower()))]
        sets.append({"id": k, **d})
    write("phrases", sets)
    contrast = docs(source, "contrast")
    rows = [{"id": k, **contrast[k]} for k in order("contrast", contrast)]
    write("contrast", sorted(rows, key=lambda x: LEVELS.index(x["level"])))
    sounds = docs(source, "sounds")
    write("sounds", [{"id": k, **sounds[k]} for k in order("sounds", sounds)])
    speech = docs(source, "speech")
    write("stress", [{"id": k, **speech[k]} for k in order("speech", speech) if k.startswith("stress")])
    write("fast", [{"id": k, **speech[k]} for k in order("speech", speech) if k.startswith("fast")])

    # 3.1: written in Scripts/library/manuscripts, one file for each lesson, article, conversation, mission and drill.
    for kind, prefix in (("grammar", ""), ("writing", ""), ("produce", ""), ("articles", ""), ("situations", "sit-"), ("missions", ""), ("drills", "drill-")):
        found = docs(source, kind)
        rows = [{"id": prefix + k, **found[k]} for k in sorted(found)]
        write(kind, sorted(rows, key=lambda x: LEVELS.index(x.get("level", "A1"))))

    step = docs(source, "step")
    forms = []
    for f in "1234":
        keys = [f"f{f}-reading{p}" for p in range(1, 5)] + [f"f{f}-structure1", f"f{f}-structure2", f"f{f}-listening", f"f{f}-analysis"]
        if all(k in step for k in keys):
            forms.append({"id": "step-" + f, "reading": [step[k] for k in keys[:4]], "structure": step[keys[4]]["quiz"] + step[keys[5]]["quiz"],
                          "listening": step[keys[6]]["parts"], "analysis": step[keys[7]]["quiz"]})
    write("step", forms)

    # Words: never one the course already teaches, nor one that is only another form of a word already here.
    course = set()
    for level in json.load(open(os.path.join(ROOT, "EnglishNova/Resources/Curriculum/curriculum.json"), encoding="utf-8"))["levels"]:
        for unit in level["units"]:
            for lesson in unit["lessons"]:
                course |= {w["english"].lower() for w in lesson["vocabulary"]}
    # sources/words.json was read and corrected word by word, and is already in order of use (Docs/CONTENT_QUALITY_RULES.md).
    words, taken = [], set(course)
    for path in sorted(glob.glob(os.path.join(source, "words", "*.json"))):
        for x in json.load(open(path, encoding="utf-8"))["items"]:
            w = x["w"].lower()
            if x["l"] not in LEVELS or w in taken:
                raise SystemExit(f"word already taught, or without a level: {w}")
            taken.add(w)
            words.append({k: x[k] for k in ("w", "l", "pos", "ipa", "ar", "chunk", "chunkAr", "ex", "exAr")})
    words.sort(key=lambda x: LEVELS.index(x["l"]))   # stable: most-used first inside each level
    write("words", words)
    daily = [x for x in words if x["l"] in ("A2", "B1") and len(x["w"]) > 4]
    daily.sort(key=lambda x: hashlib.sha256(x["w"].encode()).hexdigest())
    with open(os.path.join(OUT, "daily_words.json"), "w", encoding="utf-8") as f:
        json.dump([{k: x[k] for k in ("w", "ar", "ex", "exAr")} for x in daily[:400]], f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "sources"))
