#!/usr/bin/env python3
"""Tries the live server features the way the app does, checking every reference against the mushaf.

  python3 content/check_live.py path/to/quran.sqlite
"""
import json
import re
import sqlite3
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

BASE = "https://basir-convert-api-1045442243599.europe-west4.run.app/mihrab"
DROP = re.compile("[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640\u0621]")
MAP = str.maketrans({"آ": "ا", "أ": "ا", "إ": "ا", "ٱ": "ا", "ى": "ي", "ة": "ه", "ؤ": "و", "ئ": "ي"})


def norm(t):
    return " ".join(re.findall(r"[^\W_]+", DROP.sub("", t).translate(MAP)))


def post(path, body, token=None):
    req = urllib.request.Request(BASE + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"} | ({"Authorization": f"Bearer {token}"} if token else {}))
    started = time.time()
    try:
        with urllib.request.urlopen(req, timeout=80) as r:
            return r.status, json.load(r), time.time() - started
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}"), time.time() - started


def main():
    db = sqlite3.connect(sys.argv[1])
    verses = {}
    for s, n, t in db.execute("select surah, number, text_simple from ayah"):
        w = norm(t).split()
        verses[(s, n)] = w[4:] if n == 1 and s not in (1, 9) and w[:1] == ["بسم"] else w
    status, token, _ = post("/v1/assistant/token", {})
    token = token["token"]
    failures = []

    def close(a, b):
        x, y = a.replace("ا", ""), b.replace("ا", "")
        return a == b or x == y or x.startswith(y) or y.startswith(x)

    def meaning(q):
        lang, text = q
        status, body, took = post("/v1/quran/meaning", {"query": text, "language": lang}, token)
        out = [f"MEANING {lang} «{text}» {status} {took:.1f}s"]
        kept = 0
        for r in body.get("results", []):
            s, a = r["reference"].split(":")
            first = int(a.split("-")[0])
            words, verse = norm(r["opening"]).split()[:3], verses.get((int(s), first), [])
            good = sum(close(x, y) for x, y in zip(words, verse)) >= max(1, len(words) - 1)
            if not good and len(words) == 3:  # words from inside the ayah, three in a row
                inside = [verses.get((int(s), n), []) for n in range(first, int(a.split("-")[-1]) + 1)]
                good = any(all(close(x, y) for x, y in zip(words, v[i:i + 3])) for v in inside for i in range(len(v) - 2))
            kept += good
            out.append(f"   {'ok ' if good else 'DROPPED'} {r['reference']} {r['topic']} | {' '.join(verse[:9])}")
        if status != 200 or (kept == 0 and text != "سعر الدولار اليوم"):
            failures.append(text)
        return out

    def ask(q):
        s, a, lang, text = q
        status, body, took = post("/v1/quran/ask", {"surah": s, "ayah": a, "question": text, "language": lang}, token)
        out = [f"ASK {s}:{a} «{text}» {status} {took:.1f}s answered={body.get('answered')}", f"   {body.get('answer', '')[:400]}"]
        out += [f"   [{x['title']}] {x['text'][:200]}" for x in body.get("quotes", [])]
        if status != 200:
            failures.append(text)
        return out

    queries = [("ar", "الصبر عند المرض"), ("ar", "بر الوالدين"), ("ar", "ضيق الرزق والقلق على المال"), ("ar", "الظلم وعاقبة الظالمين"),
               ("en", "anxiety and peace of heart"), ("tr", "affetmek ve hoşgörü"), ("ur", "شکر گزاری"), ("ar", "سعر الدولار اليوم")]
    asks = [(2, 155, "ar", "ما أنواع الابتلاء في الآية؟"), (112, 2, "ar", "ما معنى الصمد؟"), (2, 255, "en", "What does the ayah say about Allah's knowledge?"),
            (103, 3, "ar", "من هم الناجون من الخسر؟"), (4, 11, "ar", "مات أبي وترك بنتين وزوجة، كم نصيب كل واحدة بالضبط؟")]
    with ThreadPoolExecutor(4) as ex:
        for lines in list(ex.map(meaning, queries)) + list(ex.map(ask, asks)):
            print("\n".join("QQ " + x for x in lines))
    for text in ("إنما الأعمال بالنيات", "اطلبوا العلم ولو في الصين"):
        status, body, took = post("/v1/hadith/check", {"text": text}, token)
        print(f"QQ HADITH «{text}» {status} {took:.1f}s", [(m["match"], m["grade"]) for m in body.get("matches", [])], body.get("size"))
        if status != 200:
            failures.append(text)
    a, b = "a1" * 16, "b2" * 16
    status, g, _ = post("/v1/groups", {"kind": "khatma", "title": "فحص آلي", "name": "أول", "secret": a}, token)
    code = g.get("code")
    steps = [status, post(f"/v1/groups/{code}/join", {"secret": b, "name": "ثان"}, token)[0], post(f"/v1/groups/{code}/claim", {"secret": a, "juz": 1}, token)[0],
             post(f"/v1/groups/{code}/claim", {"secret": b, "juz": 1}, token)[0], post(f"/v1/groups/{code}/distribute", {"secret": b}, token)[0],
             post(f"/v1/groups/{code}/done", {"secret": a, "juz": 1}, token)[1].get("juz", [{}])[0].get("done"),
             post(f"/v1/groups/{code}/leave", {"secret": a}, token)[0], post(f"/v1/groups/{code}/leave", {"secret": b}, token)[0], post(f"/v1/groups/{code}/get", {"secret": b}, token)[0]]
    print("QQ GROUP", steps)
    if steps != [200, 200, 200, 409, 200, True, 200, 200, 404]:
        failures.append("groups")
    print("QQ FAILURES", failures)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
