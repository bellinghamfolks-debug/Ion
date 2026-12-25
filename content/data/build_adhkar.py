#!/usr/bin/env python3
"""Builds ios/Mihrab/Resources/Content/adhkar.json and duas.json from adhkar_source.py.

  python3 content/data/build_adhkar.py                      write the two files
  python3 content/data/build_adhkar.py --check              fail if they are out of date or invalid
  python3 content/data/build_adhkar.py --reference FILE     also compare every text, word for word,
                                                            with a digital copy of Hisn al-Muslim

Diacritics come from tashkeel.json (item id -> fully vowelled text, "id#n" for the n-th text part).
A vowelled text is used only if, with its marks removed, it is letter for letter the source text,
so adding diacritics can never change a word.
"""
import json
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import adhkar_source as src  # noqa: E402

OUT = HERE.parents[1] / "ios" / "Mihrab" / "Resources" / "Content"
TASHKEEL = HERE / "tashkeel.json"
MEANINGS = HERE / "meanings_en.json"   # complete English translations of the said words (reviewed)

MARKS = re.compile(r"[\u064B-\u0652\u0670\u0640\u06E1]")   # harakat, tanwin, shadda, sukun, dagger alef, tatweel

# Where an entry deliberately differs from the digital copy of Hisn al-Muslim, and why.
# Everything else must match it word for word.
DIFFERENCES = {
    "d-karb": "«ورب الأرض» ثابتة في البخاري ومسلم، وسقطت من النسخة الرقمية",
    "h-38-1": "«أن يفرط عليّ» كما في الأدب المفرد؛ في النسخة الرقمية «على» تصحيفًا",
    "h-17-5": "التسبيح «وسبحان الله بكرة وأصيلًا» مكتوب ثلاثًا كما في رواية أبي داود بدل «ثلاثًا» بين قوسين",
    "h-13-1": "جمعت ألفاظ الحديث من رواياته الأربع في الكتاب في نص واحد، وصحح «نورًا على نور»",
    "d-enter": "جمع ذكرا دخول المسجد في الكتاب في نص واحد",
    "s-ruya": "الكتاب يذكر الفعل «يستعيذ بالله» دون لفظ، فاللفظ هنا هو الاستعاذة المعروفة",
    "h-126-1": "الكتاب يقول «فليدع له بالبركة» دون لفظ، فاللفظ هنا الدعاء بالبركة",
    "h-111-1": "الحديث يأمر بسؤال الله من فضله دون لفظ، فاللفظ هنا سؤال الفضل",
    "h-111-2": "الحديث يأمر بالتعوذ دون لفظ، فاللفظ هنا الاستعاذة المعروفة",
    "h-117-1": "الحديث يذكر التكبير فعلًا، واللفظ «الله أكبر»",
    "h-122-1": "الحديث يذكر التكبير مع كل حصاة، واللفظ «الله أكبر»",
    "t-ascend": "الحديث يذكر التكبير عند الصعود فعلًا، واللفظ «الله أكبر»",
    "t-descend": "الحديث يذكر التسبيح عند النزول فعلًا، واللفظ «سبحان الله»",
    "h-34-1": "اللفظ «سبحان الملك القدوس» مأخوذ من وصف الحديث، والزيادة في الملاحظة",
    "a-repeat": "الكتاب يصف الإجابة، واللفظ عند الحيعلتين «لا حول ولا قوة إلا بالله»",
    "h-110-1": "الرد «وعليكم» كما في الحديث",
    "s-aslamtu": "«رغبة ورهبة» بترتيب لفظ البخاري ومسلم؛ في النسخة الرقمية «رهبة ورغبة»",
    "d-istikhara": "نص الدعاء دون كلام الراوي («يسمي حاجته»، «أو قال: عاجله وآجله») الذي يتخلله في الكتاب",
    "a-shahada": "«وبمحمد رسولًا»؛ في النسخة الرقمية «وبمحمدًا» خطأ مطبعي",
    "h-64-3": "«وأحْيِ» بصيغة الأمر؛ في النسخة الرقمية «وأحيي» خطأ مطبعي",
    "h-17-2": "«وبحمدك»؛ في النسخة الرقمية مفصولة «وبحمد ك»",
    "h-17-6": "«وما أسررت وما أعلنت» كما في البخاري؛ سقطت «وما» من النسخة الرقمية",
    "h-55-1": "«وارفع درجته»؛ في النسخة الرقمية «ورفع» خطأ مطبعي",
    "h-57-2": "«موازينهما» للوالدين؛ في النسخة الرقمية «موازينها» خطأ مطبعي",
    "h-71-1": "«ورزقنيه»؛ في النسخة الرقمية «وزرقنيه» خطأ مطبعي",
    "h-115-1": "«ما لا يعلمون»؛ في النسخة الرقمية «مالا» متصلة",
    "w-taar": "«اللهم اغفر لي» بعد الذكر مباشرة؛ في الكتاب يفصل بينهما قول الراوي «ثم دعا»",
    "h-119-1": "الآية من المصحف ثم «أبدأ بما بدأ الله به» ثم الذكر؛ التكبير والتوحيد فعلًا في الملاحظة",
}


def strip(text):
    return MARKS.sub("", text)


def norm(text):
    t = strip(text)
    t = re.sub("[إأآٱ]", "ا", t).replace("ى", "ي").replace("ة", "ه").replace("ؤ", "و").replace("ئ", "ي").replace("ء", "")
    t = t.replace("السموات", "السماوات").replace("الرحمان", "الرحمن")
    t = re.sub(r"[^\u0621-\u064A\s]", " ", t)          # punctuation, brackets, digits
    return " ".join(t.split())


def load_tashkeel():
    if not TASHKEEL.exists():
        return {}
    return json.loads(TASHKEEL.read_text(encoding="utf-8"))


def vowelled(key, base, table, errors):
    value = table.get(key)
    if not value:
        return base
    if strip(value).split() != strip(base).split():
        errors.append(f"{key}: the vowelled text changes letters or words; it is not used")
        return base
    return value


def build(errors):
    table = load_tashkeel()
    meanings = json.loads(MEANINGS.read_text(encoding="utf-8")) if MEANINGS.exists() else {}
    seen = set()

    def item(raw):
        if raw["id"] in seen:
            errors.append(f"duplicate id {raw['id']}")
        seen.add(raw["id"])
        out = {"id": raw["id"], "type": raw["type"]}
        if raw["type"] == "quran":
            out["quran"] = raw["quran"]
        elif "parts" in raw:
            built, n = [], 0
            for p in raw["parts"]:
                if "text" in p:
                    built.append({"text": vowelled(f"{raw['id']}#{n}", p["text"], table, errors)})
                    n += 1
                else:
                    built.append({"quran": p["quran"]})
            out["parts"] = built
            out["text"] = " … ".join(p["text"] for p in built if "text" in p)   # older readers
        else:
            out["text"] = vowelled(raw["id"], raw["text"], table, errors)
        out["repeat"] = raw["repeat"]
        out["source"] = raw["source"]
        if raw.get("note"):
            out["note"] = raw["note"]
        if raw.get("note_en"):
            out["note_en"] = raw["note_en"]
        out["meaning_en"] = meanings.get(raw["id"]) or raw.get("meaning_en") or ""
        if not out["source"]:
            errors.append(f"{raw['id']}: no source")
        if raw["type"] != "quran" and not out.get("text"):
            errors.append(f"{raw['id']}: no text")
        if not out["meaning_en"]:
            errors.append(f"{raw['id']}: no English meaning")
        if re.search(r"\(\s*(ثلاث|سبع|عشر|مائة|أربع)", out.get("text", "")):
            errors.append(f"{raw['id']}: a repeat count is inside the text; put it in repeat and note")
        return out

    adhkar = {"version": 3, "reviewStatus": "pending", "categories": [
        {"id": cid, "titleKey": f"adhkar.{cid}", "symbol": sym, "items": [item(x) for x in items]}
        for cid, sym, items in src.ADHKAR_CATEGORIES]}
    duas = {"version": 3, "reviewStatus": "pending", "categories": [
        {"id": cid, "titleKey": f"duas.{cid}", "symbol": sym, "items": [item(x) for x in src.duas[cid]]}
        for cid, sym in src.DUA_CATEGORIES]}
    return adhkar, duas


EVENING_TO_MORNING = [("أمسينا", "أصبحنا"), ("وأمسى", "وأصبح"), ("أمسيت", "أصبحت"), ("أمسى", "أصبح"),
                      ("هذه الليلة", "هذا اليوم"), ("فتحها", "فتحه"), ("ونصرها", "ونصره"), ("ونورها", "ونوره"),
                      ("وبركتها", "وبركته"), ("وهداها", "وهداه"), ("ما فيها", "ما فيه"), ("ما بعدها", "ما بعده")]


def as_morning(text):
    t = strip(text)
    for evening, morning in EVENING_TO_MORNING:
        t = t.replace(evening, morning)
    return t


def compare(reference_path, report):
    """Every hadith text must be found word for word in its Hisn al-Muslim chapter (diacritics aside)."""
    book = json.loads(pathlib.Path(reference_path).read_text(encoding="utf-8"))
    chapters = list(book.values())
    items = [x for _, _, xs in src.ADHKAR_CATEGORIES for x in xs] + [x for xs in src.duas.values() for x in xs]
    checked = 0
    for raw in items:
        ch = raw.get("ch")
        if raw["type"] == "quran" or ch is None:
            continue
        texts = [p["text"] for p in raw["parts"] if "text" in p] if "parts" in raw else [raw["text"]]
        # The book gives the evening wording of morning adhkar in its notes ("وإذا أمسى قال ...").
        chapter = norm(" ".join(chapters[ch]["text"] + chapters[ch].get("footnote", [])))
        for t in texts:
            checked += 1
            if norm(t) in chapter:
                continue
            # Evening adhkar: the book writes out only the wording that changes ("وإذا أمسى قال ...") and
            # says the rest is as in the morning; turned back into the morning wording, it must be in the book.
            if raw["id"].startswith("e-") and norm(as_morning(t)) in chapter:
                continue
            words = norm(t).split()
            missing = [w for w in words if w not in chapter.split()]
            reason = DIFFERENCES.get(raw["id"])
            report.append({"id": raw["id"], "chapter": ch, "accepted": bool(reason), "reason": reason or "",
                           "words not in the chapter": missing[:12]})
    return checked


def main():
    errors = []
    adhkar, duas = build(errors)
    files = {"adhkar.json": adhkar, "duas.json": duas}
    if "--reference" in sys.argv:
        report = []
        checked = compare(sys.argv[sys.argv.index("--reference") + 1], report)
        unexplained = [r for r in report if not r["accepted"]]
        print(f"Hisn al-Muslim comparison: {checked} texts, {len(report) - len(unexplained)} documented differences, "
              f"{len(unexplained)} unexplained")
        for r in report:
            print(("  ok  " if r["accepted"] else "  !!  ") + json.dumps(r, ensure_ascii=False))
        if unexplained:
            errors.append(f"{len(unexplained)} texts differ from Hisn al-Muslim without a documented reason")
    if errors:
        print("adhkar build: FAILED")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    if "--check" in sys.argv:
        stale = [n for n, obj in files.items()
                 if (OUT / n).read_text(encoding="utf-8") != json.dumps(obj, ensure_ascii=False, indent=1) + "\n"]
        if stale:
            print("adhkar files are out of date:", ", ".join(stale), "— run content/data/build_adhkar.py")
            sys.exit(1)
        print("adhkar files: OK")
        return
    for name, obj in files.items():
        (OUT / name).write_text(json.dumps(obj, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    counts = {n: sum(len(c["items"]) for c in o["categories"]) for n, o in files.items()}
    print("wrote", counts)


if __name__ == "__main__":
    main()
