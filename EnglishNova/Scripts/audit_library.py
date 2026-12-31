#!/usr/bin/env python3
"""Checks the whole bundled library against Docs/CONTENT_QUALITY_RULES.md: what only shows when everything is read together
(repeated openings, twins, giveaway answers), and what no single item may contain. Exits 1 on any fault."""
import collections, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.path.join(ROOT, "EnglishNova/Resources/Library")
VOICES = {"us-female", "us-male", "uk-female", "uk-male", "young-female", "young-male", "narrator"}
LEVELS = {"A1", "A2", "B1", "B2", "C1"}
ARABIC = re.compile(r"[\u0600-\u06FF]")
LITERAL = re.compile(r"خاصتي|خاصتنا|خاصتك|القيام ب|(?<![\u0600-\u06FF])تم [\u0600-\u06FF]")
FILLER = re.compile(r"^(welcome back|hello and welcome|today,? we (will|are going to)|in today's episode)|amazing journey|let us (begin|start|explore)|and remember,", re.I)
SIGHT = re.compile(r"look at the (picture|image|photo)|shown (above|below)|in the (picture|image) (above|below)|انظر إلى الصورة|في الصورة", re.I)
GLUED = re.compile(r"[\u0600-\u06FF][A-Za-z]|[A-Za-z](?![،؛؟])[\u0600-\u06FF]| [،؛؟]")
faults, notes = [], []


def fault(where, what): faults.append(f"{where}: {what}")
def load(name):
    path = os.path.join(LIB, name + ".json")
    return json.load(open(path, encoding="utf-8"))["items"] if os.path.exists(path) else []
def norm(text): return re.sub(r"[^a-z0-9 ]", "", text.lower()).strip()


def quiz(where, items):
    for q in items:
        c = q["choices"]
        if len(set(map(str.lower, c))) != len(c) or q["answer"] not in c: fault(where, f"choices of “{q['q'][:50]}”")
        if len(c) not in (3, 4): fault(where, "number of choices")
        if not ARABIC.search(q["why"]): fault(where, f"no Arabic reason: {q['q'][:50]}")
        if re.search(r"all of the above|none of the above|both a and b", " ".join(c), re.I): fault(where, "lazy choice")
        QUIZ.append((where, q))


def english(where, text):
    if ARABIC.search(text): fault(where, f"Arabic in English: {text[:60]}")
    if FILLER.search(text): fault(where, f"filler: {text[:60]}")
    if SIGHT.search(text): fault(where, f"needs sight: {text[:60]}")
def arabic(where, text):
    if not ARABIC.search(text): fault(where, f"not Arabic: {text[:60]}")
    if LITERAL.search(text): fault(where, f"literal Arabic: {text[:60]}")
    if GLUED.search(text): fault(where, f"glued: {text[:60]}")


def piece(p, sentences):
    where = p["id"]
    if p["level"] not in LEVELS: fault(where, "level")
    arabic(where, p["titleAr"])
    for line in p["lines"]:
        english(where, line["text"]); arabic(where, line["ar"])
        if line["voice"] not in VOICES: fault(where, "voice " + line["voice"])
        if len(line["text"].split()) >= 6: sentences.append((norm(line["text"]), where))
    by = collections.defaultdict(set)
    for line in p["lines"]: by[line["speaker"]].add(line["voice"])
    if any(len(v) > 1 for v in by.values()): fault(where, "a speaker changes voice")
    quiz(where, p["quiz"])


def once(what, pairs, limit=1):
    seen = collections.defaultdict(list)
    for text, where in pairs: seen[text].append(where)
    for text, where in seen.items():
        if len(where) > limit: fault(what, f"“{text[:70]}” in {', '.join(where[:4])}")


def openings(what, texts, share):
    """No way of starting may dominate a set: three identical first words, at most `share` of it."""
    if len(texts) < 40: return
    count = collections.Counter(" ".join(norm(t).split()[:3]) for t in texts)
    for text, n in count.most_common(5):
        if n > max(4, share * len(texts)): fault(what, f"{n} of {len(texts)} start with “{text}”")


QUIZ, lines = [], []
pieces = load("podcasts") + load("careers") + load("situations") + [p for s in load("books") + load("seasons") for p in s["parts"]]
for p in pieces: piece(p, lines)
once("same sentence twice", lines)
once("same title", [(norm(p["title"]), p["id"]) for p in pieces])
openings("first lines of episodes", [p["lines"][0]["text"] for p in pieces], 0.03)

for f in load("step"):
    for k in ("structure", "analysis"): quiz(f["id"] + "-" + k, f[k])
    for r in f["reading"]: quiz(f["id"] + "-reading", r["quiz"]); english(f["id"], r["passage"])
    for r in f["listening"]: quiz(f["id"] + "-listening", r["quiz"])
    n = (sum(len(r["quiz"]) for r in f["reading"]), len(f["structure"]), sum(len(r["quiz"]) for r in f["listening"]), len(f["analysis"]))
    if any(a < b * 0.85 for a, b in zip(n, (40, 30, 20, 10))): fault(f["id"], f"too few questions {n}")
once("same question twice", [(norm(q["q"]) + "|" + norm(" ".join(sorted(q["choices"]))), w) for w, q in QUIZ])

for f in load("foundation"):
    arabic(f["id"], f["introAr"]); quiz(f["id"], f["quiz"])
    for x in f["items"]: english(f["id"], x["en"]); arabic(f["id"], x["ar"])
phrases = [(x, s["id"]) for s in load("phrases") for x in s["items"]]
once("same phrase", [(norm(x["en"]), i) for x, i in phrases])
openings("phrase examples", [x["ex"] for x, _ in phrases], 0.02)
for x, i in phrases:
    english(i, x["ex"]); arabic(i, x["ar"]); arabic(i, x["exAr"])
for c in load("contrast"):
    quiz("contrast " + c["id"], c["quiz"])
    for k in ("arabicWay", "englishWay"): arabic("contrast " + c["id"], c[k])
    for m in c["mistakes"]:
        if m["wrong"] == m["right"] or (norm(m["wrong"]) == norm(m["right"]) and "الترقيم" not in c["titleAr"] and "." not in m["right"][:-1]): fault("contrast " + c["id"], "wrong = right")
for s in load("sounds"):
    for x in s["pairs"]:
        if x["a"].lower() == x["b"].lower(): fault(s["id"], "pair")
for s in load("stress") + load("fast"):
    for x in s["items"]: arabic(s["id"], x["ar"]); arabic(s["id"], x["tipAr"])

# 3.1: production, grammar, writing, articles, missions and drills
KINDS = {"tr", "re", "fix", "fill", "say", "pt"}
TESTS = {"words", "has", "none", "paragraphs", "sentences", "capitals", "self"}
exercises = []
def produce(where, items):
    for x in items:
        exercises.append((x, where))
        if x["kind"] not in KINDS or not x["answers"]: fault(where, "exercise kind or answers: " + x["ask"])
        arabic(where, x["ask"]); arabic(where, x["why"])
        for a in x["answers"] + [x["given"]]: english(where, a)
        if x["kind"] == "fill" and ("____" not in x["given"] or any(len(a.split()) > 5 for a in x["answers"])): fault(where, "blank: " + x["given"])
        if x["kind"] == "tr" and not re.search(r"[:：]", x["ask"]): fault(where, "nothing to translate: " + x["ask"])
        if x["kind"] not in ("fill", "say") and not where.startswith("w-") and re.search(r"\w$", x["answers"][0]) and re.search(r"[.?!]$", x["given"]) and len(x["answers"][0].split()) > 3: fault(where, "no end mark: " + x["answers"][0])
for g in load("grammar"):
    quiz(g["id"], g["quiz"]); produce(g["id"], g["produce"]); produce(g["id"] + " later", g["later"])
    for text in g["explain"]: arabic(g["id"], text)
    for x in g["examples"]: english(g["id"], x["en"]); arabic(g["id"], x["ar"])
    for m in g["mistakes"]:
        arabic(g["id"], m["whyAr"])
        if m["wrong"] == m["right"]: fault(g["id"], "wrong = right")
    taught = {norm(x["given"]) + "|" + norm(" ".join(x["answers"])) for x in g["produce"]}
    if any(norm(x["given"]) + "|" + norm(" ".join(x["answers"])) in taught for x in g["later"]): fault(g["id"], "the later check repeats an exercise")
for w in load("writing"):
    produce(w["id"], w["produce"]); arabic(w["id"], w["task"]); arabic(w["id"], w["goalAr"])
    for c in w["checks"]:
        arabic(w["id"], c["ar"])
        if c["test"].split()[0] not in TESTS: fault(w["id"], "check " + c["test"])
for x in load("produce"): produce(x["id"], x["produce"])
once("same exercise", [(x["kind"] + "|" + norm(x["given"]) + "|" + norm(x["answers"][0]), w) for x, w in exercises])
once("same translation asked twice", [(x["ask"], w) for x, w in exercises if x["kind"] == "tr"])
for r in load("articles"):
    arabic(r["id"], r["titleAr"]); quiz(r["id"], r["quiz"])
    for q in r["paragraphs"]: english(r["id"], q["text"]); arabic(r["id"], q["ar"])
once("same article sentence", [(norm(s), r["id"]) for r in load("articles") for q in r["paragraphs"] for s in re.split(r"(?<=[.!?]) ", q["text"]) if len(s.split()) >= 6])
for m in load("missions"):
    for text in [m["titleAr"], m["situation"]] + m["goals"] + [x["ar"] for x in m["phrases"] + m["model"]]: arabic(m["id"], text)
    for text in [m["role"]] + [x["en"] for x in m["phrases"] + m["model"]]: english(m["id"], text)
for s in load("drills"):
    arabic(s["id"], s["adviceAr"])
    for x in s["sentences"]: english(s["id"], x["en"]); arabic(s["id"], x["ar"])
once("same drill sentence", [(norm(x["en"]), s["id"]) for s in load("drills") for x in s["sentences"]])
for kind in ("grammar", "writing", "produce", "articles", "missions", "situations", "drills"):
    once("same title in " + kind, [(norm(x["title"]), x["id"]) for x in load(kind)])
ids = collections.Counter(x["id"] for kind in ("podcasts", "books", "seasons", "careers", "foundation", "phrases", "contrast", "sounds", "stress", "fast", "step", "grammar", "writing", "produce", "articles", "situations", "missions", "drills")
                          for x in [x for y in load(kind) for x in [y] + y.get("parts", [])])
for i, n in ids.items():
    if n > 1: fault("ids", i)

words = load("words")
course = {w["english"].lower() for level in json.load(open(os.path.join(ROOT, "EnglishNova/Resources/Curriculum/curriculum.json"), encoding="utf-8"))["levels"]
          for unit in level["units"] for lesson in unit["lessons"] for w in lesson["vocabulary"]}
def bare(text): return re.sub("[\u064B-\u0652\u0640]", "", text)
once("same meaning for two words of one kind", [(bare(x["ar"]) + "|" + x["pos"], x["w"]) for x in words])   # a quiz would have two right answers
once("same ready phrase", [(norm(x["chunk"]), x["w"]) for x in words])
once("same word", [(x["w"].lower(), x["l"]) for x in words])
once("same example", [(norm(x["ex"]), x["w"]) for x in words])
openings("word examples", [x["ex"] for x in words], 0.01)
IRREGULAR = json.load(open(os.path.join(ROOT, "Scripts/library/irregular.json"), encoding="utf-8"))
def used(word, text):
    text = " " + norm(text.replace("-", " ")) + " "
    for w in norm(word.replace("-", " ")).split():
        if w in ("your", "yourself"): continue        # "find your feet": he found his feet
        forms = [w, w[:-1]] + IRREGULAR.get(w, [])
        if not any(f and re.search(r"\b" + re.escape(f), text) for f in forms): return False
    return True
for x in words:
    i = "word " + x["w"]
    if x["w"].lower() in course: fault(i, "already taught in a lesson")
    if len(x["ar"].split()) > 7: fault(i, "meaning too long to hear: " + x["ar"])
    if not used(x["w"], x["chunk"]): fault(i, "phrase lacks the word: " + x["chunk"])
    if x["l"] not in LEVELS: fault(i, "level")
    if not re.fullmatch(r"/[^/]+/", x["ipa"]): fault(i, "IPA " + x["ipa"])
    english(i, x["ex"]); arabic(i, x["ar"]); arabic(i, x["exAr"]); arabic(i, x["chunkAr"])
    if not used(x["w"], x["ex"]): fault(i, "example lacks the word: " + x["ex"])
    if len(x["ex"].split()) < 4: fault(i, "example too thin: " + x["ex"])
if words and sum(x["ex"].startswith("The ") for x in words) > len(words) / 7: fault("words", "too many examples start with The")

if len(QUIZ) >= 60:
    longest = sum(len(q["answer"]) > max(len(c) for c in q["choices"] if c != q["answer"]) * 1.15 for _, q in QUIZ)
    if longest > 0.33 * len(QUIZ): fault("quizzes", f"the answer is clearly the longest in {longest} of {len(QUIZ)}")
    first = collections.Counter(q["choices"].index(q["answer"]) for _, q in QUIZ if len(q["choices"]) == 3)
    if first and max(first.values()) > 0.42 * sum(first.values()): fault("quizzes", f"answers sit in one place: {dict(first)}")

counts = {n: len(load(n)) for n in ("podcasts", "books", "seasons", "careers", "foundation", "phrases", "contrast", "sounds", "stress", "fast", "step", "words",
                                    "grammar", "writing", "produce", "articles", "situations", "missions", "drills")}
print(counts, "questions:", len(QUIZ), "exercises:", len(exercises))
for line in faults[:80]: print(" -", line)
print("Library audit:", "PASS" if not faults else f"{len(faults)} FAULTS")
sys.exit(bool(faults))
