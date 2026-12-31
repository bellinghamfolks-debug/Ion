#!/usr/bin/env python3
"""Reads the 3.1 manuscripts (grammar, writing, produce, articles, situations, missions, drills, C1) and writes sources/.

    python3 Scripts/library/manuscripts/make31.py [kind …]        nothing is written for a file with a fault

grammar    @id|level|title|titleAr   P: explanation  F: form|when  E: en | ar  !wrong|right|why  ?q|right|w|w|why
           >kind|ask|given|answer / answer|why      <kind|…  (the later check: new sentences, same rule)
writing    @id|level|title|titleAr|goal   T: task   O: plan step   *phrase|ar   G: good line   B: weak line   D: difference
           >…   K: check|ar     (check: words 30-60 / has a / b / paragraphs 3 / sentences 4 / none a / b / self)
produce    @id|level|title|titleAr   >…
articles   @id|level|title|titleAr|area   P: paragraph   A: its Arabic   ?kind|q|right|w|w|why   +word|ar
missions   @id|level|title|titleAr|area   S: situation (ar)   R: partner's role (en)   Q: partner's opening | ar
           N: goal (ar)   *phrase|ar   M: model answer | ar
drills     @id|title|titleAr   I: advice   E: en | ar
situations, podcasts, books, seasons, careers: see scr.py
Kinds of production: tr translate, re rewrite, fix correct, fill missing words, say answer in a conversation, pt punctuation (exact)."""
import collections, glob, json, os, re, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
SRC = os.path.join(os.path.dirname(HERE), "sources")
from scr import AR, OK, UK, V, W, STOCK
import scr
KINDS = {"tr", "re", "fix", "fill", "say", "pt"}
SKILL = {"infer": "استنتاج", "purpose": "غرض", "word": "كلمة", "detail": "تفصيل", "main": "فكرة", "tone": "نبرة"}
bad = collections.Counter()


def fault(i, what): bad[i] += 1; print(i, what)
def split(s, n=None):
    p = [x.strip() for x in s.split("|")]
    if n and len(p) != n: raise ValueError(f"{len(p)} parts, not {n}")
    return p


def quiz(p, kind=None):
    q = {"q": p[0], "choices": p[1:-1], "answer": p[1], "why": p[-1]}
    if len(set(map(str.lower, q["choices"]))) < len(q["choices"]) or not AR.search(q["why"]): raise ValueError("quiz")
    if kind: q["kind"] = kind
    return q


def produce(s):
    k, ask, given, a, why = split(s, 5)
    a = [x.strip() for x in re.split(r"\s+/\s+", a)]
    if k not in KINDS: raise ValueError("kind " + k)
    if not AR.search(ask) or not AR.search(why): raise ValueError("needs Arabic")
    if AR.search(given) or any(AR.search(x) for x in a): raise ValueError("Arabic in English")
    if k in ("re", "fix", "fill", "pt") and not given: raise ValueError("nothing given")
    if k == "fill" and "____" not in given: raise ValueError("no blank")
    if k != "pt" and given and any(" ".join(W(x)) == " ".join(W(given)) for x in a): raise ValueError("answer = given")
    if len(set(a)) < len(a): raise ValueError("same answer twice")
    return {"kind": k, "ask": ask, "given": given, "answers": a, "why": why}


def lines(kind):
    for f in sorted(glob.glob(os.path.join(HERE, kind, "*.txt"))):
        for n, l in enumerate(open(f, encoding="utf-8"), 1):
            if l.strip(): yield f"{os.path.basename(f)}:{n}", l.strip()


def read(kind, start, handlers):
    out = {}; cur = None
    for at, l in lines(kind):
        try:
            if l[0] == "@":
                p = split(l[1:]); cur = start(p)
                if p[0] in out: raise ValueError("id twice")
                out[p[0]] = cur; continue
            key = l[0] if l[0] in "!?><*+" else l[:2]
            body = l[len(key):].strip()
            handlers[key](cur, body)
        except Exception as e: sys.exit(f"{kind}/{at}: {e!r}: {l[:110]}")
    return out


def add(k, f): return lambda c, s: c[k].append(f(s))
def pair(a="en", b="ar"): return lambda s: dict(zip((a, b), split(s, 2)))
def head(*lists):
    return lambda p: {"level": p[1], "title": p[2], "titleAr": p[3], **({"goalAr": p[4]} if len(p) > 4 else {}), **{k: [] for k in lists}}


def spelling(i, d):
    for m in UK.findall(re.sub("[\u0600-\u06ff]+", " ", json.dumps(d, ensure_ascii=False))):
        if m.lower() not in OK: fault(i, "UK " + m)


def longest(i, qs):
    top = [max(len(c) for c in q["choices"] if c != q["answer"]) for q in qs]
    n = sum(len(q["answer"]) > 1.15 * t and len(q["answer"]) > t + 3 for q, t in zip(qs, top))
    if n > len(qs) / 2: fault(i, f"answer longest {n}/{len(qs)}: " + "; ".join(q["answer"] for q, t in zip(qs, top) if len(q["answer"]) > 1.15 * t and len(q["answer"]) > t + 3))


def grammar():
    def form(s): return dict(zip(("form", "when"), split(s, 2)))
    H = {"P:": lambda c, s: c["explain"].append(s), "F:": add("forms", form), "E:": add("examples", pair()),
         "!": add("mistakes", lambda s: dict(zip(("wrong", "right", "whyAr"), split(s, 3)))), "?": add("quiz", lambda s: quiz(split(s, 5))),
         ">": add("produce", produce), "<": add("later", produce)}
    out = read("grammar", head("explain", "forms", "examples", "mistakes", "quiz", "produce", "later"), H)
    for i, d in out.items():
        for k, lo in (("explain", 2), ("forms", 2), ("examples", 6), ("mistakes", 3), ("quiz", 3), ("produce", 10), ("later", 4)):
            if len(d[k]) < lo: fault(i, f"{k} {len(d[k])}")
        longest(i, d["quiz"])
    return out


def writing():
    H = {"T:": lambda c, s: c.__setitem__("task", s), "O:": lambda c, s: c["plan"].append(s), "*": add("phrases", pair()),
         "G:": lambda c, s: c["good"].append(s), "B:": lambda c, s: c["weak"].append(s), "D:": lambda c, s: c["differences"].append(s),
         ">": add("produce", produce), "K:": add("checks", lambda s: dict(zip(("test", "ar"), split(s, 2))))}
    out = read("writing", head("plan", "phrases", "good", "weak", "differences", "produce", "checks"), H)
    for i, d in out.items():
        for k, lo in (("plan", 3), ("phrases", 4), ("good", 1), ("weak", 1), ("differences", 3), ("produce", 5), ("checks", 4)):
            if len(d[k]) < lo: fault(i, f"{k} {len(d[k])}")
        if not d.get("task"): fault(i, "no task")
        text = "\n".join(d["good"]); bare = " " + " ".join(W(text)) + " "
        for p in d["phrases"]:
            if "…" not in p["en"] and " " + " ".join(W(p["en"])) + " " not in bare: fault(i, "phrase not in the good model: " + p["en"])
        for c in d["checks"]:
            if not check(c["test"], text): fault(i, "the good model fails its own check: " + c["test"])
        if all(check(c["test"], "\n".join(d["weak"])) for c in d["checks"] if c["test"] != "self"): fault(i, "the weak model passes every check")
    return out


def check(test, text):
    """The same tests the app runs (WritingCheck.passes)."""
    name, _, arg = test.partition(" "); low = " " + " ".join(W(text)) + " "
    parts = [" ".join(W(x)) for x in arg.split(" / ")]
    if name == "self": return True
    if name == "words": a, b = map(int, arg.split("-")); return a <= len(text.split()) <= b
    if name == "paragraphs": return len([p for p in text.split("\n") if p.strip()]) >= int(arg)
    if name == "sentences": return len(re.findall(r"[.!?]+(?=\s|$|[\"”])", text)) >= int(arg)
    if name == "has": return any(f" {p} " in low for p in parts)
    if name == "none": return not any(f" {p} " in low for p in parts)
    if name == "capitals": return all(s[0].isupper() or not s[0].isalpha() for s in re.split(r"(?<=[.!?])\s+", text.strip()) if s)
    raise ValueError(test)


def producing():
    out = read("produce", head("produce"), {">": add("produce", produce)})
    for i, d in out.items():
        if len(d["produce"]) != 20: fault(i, f"produce {len(d['produce'])}")
        if len({p["kind"] for p in d["produce"]}) < 4: fault(i, "one kind of exercise")
    return out


ARTICLE = {"A1": (85, 170), "A2": (130, 230), "B1": (170, 320), "B2": (250, 420), "C1": (300, 520)}
def articles():
    def start(p): return {"level": p[1], "title": p[2], "titleAr": p[3], "area": p[4], "paragraphs": [], "quiz": [], "words": []}
    def q(s):
        p = split(s, 6)
        if p[0] not in SKILL: raise ValueError("kind " + p[0])
        return quiz(p[1:], p[0])
    H = {"P:": lambda c, s: c["paragraphs"].append({"text": s, "ar": ""}), "A:": lambda c, s: c["paragraphs"][-1].__setitem__("ar", s),
         "?": add("quiz", q), "+": add("words", pair())}
    out = read("articles", start, H)
    for i, d in out.items():
        n = sum(len(p["text"].split()) for p in d["paragraphs"]); lo, hi = ARTICLE[d["level"]]
        if not lo <= n <= hi: fault(i, f"{d['level']} words {n}")
        if any(not p["ar"] for p in d["paragraphs"]): fault(i, "no Arabic")
        if len(d["quiz"]) < 4 or sum(x["kind"] != "detail" for x in d["quiz"]) < 3: fault(i, "questions")
        text = " " + " ".join(" ".join(W(p["text"])) for p in d["paragraphs"]) + " "
        for w in d["words"]:
            if " " + " ".join(W(w["en"])) + " " not in text: fault(i, "word not in the article: " + w["en"])
        longest(i, d["quiz"])
    return out


def missions():
    def start(p): return {"level": p[1], "title": p[2], "titleAr": p[3], "area": p[4], "goals": [], "phrases": [], "model": []}
    H = {"S:": lambda c, s: c.__setitem__("situation", s), "R:": lambda c, s: c.__setitem__("role", s), "Q:": lambda c, s: c.__setitem__("opening", pair()(s)),
         "N:": lambda c, s: c["goals"].append(s), "*": add("phrases", pair()), "M:": add("model", pair())}
    out = read("missions", start, H)
    for i, d in out.items():
        if len(d["goals"]) != 3 or len(d["phrases"]) < 4 or not d["model"] or any(k not in d for k in ("situation", "role", "opening")): fault(i, "missing part")
        text = " " + " ".join(" ".join(W(p["en"])) for p in d["model"]) + " "
        for w in d["phrases"]:
            if "…" not in w["en"] and " " + " ".join(W(w["en"])) + " " not in text: fault(i, "phrase not in the model: " + w["en"])
    return out


def drills():
    out = read("drills", lambda p: {"title": p[1], "titleAr": p[2], "sentences": []}, {"I:": lambda c, s: c.__setitem__("adviceAr", s), "E:": add("sentences", pair())})
    for i, d in out.items():
        if len(d["sentences"]) < 8: fault(i, "sentences")
    return out


LIMITS = {"A1": (6, 20, 12), "A2": (6, 24, 17), "B1": (6, 26, 24), "B2": (6, 28, 29), "C1": (6, 34, 36)}
def pieces(kind, level=None, limits=None, nq=4):
    out = {}
    for f in sorted(glob.glob(os.path.join(HERE, kind, "*.txt"))):
        for d in scr.parse(f):
            i = d.pop("id"); lv = level or i.split("-")[0].upper()
            lo, hi, w = (limits or LIMITS)[lv]
            before = len(out); buffer = []
            real, scr.print = getattr(scr, "print", print), lambda *a: buffer.append(a)
            scr.check({**d, "id": i}, lo, hi, nq, 4, w); scr.uk({**d, "id": i}); scr.print = real
            for b in buffer: fault(i, b[1:])
            out[i] = {**d, "level": lv}
    return out


def advanced():
    """The C1 pack: 24 episodes, season 5, books 11 and 12 and ten advanced career lessons."""
    def read(path, prefix, lo, hi, nq, nw, wmax):
        rows = []
        for d in scr.parse(path):
            buffer = []; real, scr.print = getattr(scr, "print", print), lambda *a: buffer.append(a)
            scr.check(d, lo, hi, nq, nw, wmax); scr.uk(d); scr.print = real
            for b in buffer: fault(prefix + d["id"], b[1:])
            rows.append(d)
        return rows
    strip = lambda d: {k: v for k, v in d.items() if k != "id"}
    here = lambda *a: os.path.join(HERE, *a)
    save("podcasts", {d["id"]: strip(d) for d in read(here("podcasts", "c1b.txt"), "", 16, 32, 3, 5, 40)})
    careers = read(here("careers", "advanced.txt"), "", 12, 18, 4, 8, 34)
    for d in careers:
        if len(d["phrases"]) < 8 or "roleplay" not in d: fault(d["id"], "phrases or role-play")
    save("careers", {d["id"]: strip(d) for d in careers})
    episodes = [strip(d) for d in read(here("seasons", "s5.txt"), "", 20, 34, 3, 5, 40)]
    save("seasons", {f"s5-{h + 1}": episodes[h * 4:h * 4 + 4] for h in (0, 1)})
    books = {}
    for b in ("b11", "b12"):
        head, body = open(here("books", b + ".txt"), encoding="utf-8").read().split("\n", 1)
        with tempfile.NamedTemporaryFile("w", suffix=".txt", encoding="utf-8") as f:
            f.write(body); f.flush(); chapters = [strip(d) for d in read(f.name, "", 16, 34, 3, 5, 40)]
        title, titleAr, blurb = (x.strip() for x in head[1:].split("|"))
        books[b] = {"title": title, "titleAr": titleAr, "blurbAr": blurb, "chapters": chapters}
    save("books", books)


def save(folder, out):
    where = os.path.join(SRC, folder); os.makedirs(where, exist_ok=True); n = 0
    for i, d in out.items():
        spelling(i, d)
        if bad[i]: continue
        path = os.path.join(where, i + ".json"); text = json.dumps({"doc": d, "log": []}, ensure_ascii=False, indent=1)
        if not os.path.exists(path) or open(path, encoding="utf-8").read() != text: open(path, "w", encoding="utf-8").write(text)
        n += 1
    print(f"{folder}: {n} of {len(out)}", dict(sorted(collections.Counter(d.get("level", "-") for d in out.values() if isinstance(d, dict)).items())))


ALL = {"grammar": grammar, "writing": writing, "produce": producing, "articles": articles, "missions": missions, "drills": drills,
       "situations": lambda: pieces("situations")}
if __name__ == "__main__":
    if not sys.argv[1:] or "advanced" in sys.argv: advanced()
    for k in [a for a in sys.argv[1:] if a != "advanced"] if sys.argv[1:] else ALL:
        if os.path.isdir(os.path.join(HERE, k)): save(k, ALL[k]())
    sys.exit(bool(bad))
