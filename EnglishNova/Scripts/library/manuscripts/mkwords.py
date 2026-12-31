"""words/c1-*.txt → ../sources/words/c1.json. One line: word|kind|meaning|phrase|its meaning|example|its meaning[|/IPA/]
The order is shuffled the same way every time, so lessons are not alphabetical. Scripts/audit_library.py does the checking."""
import glob, hashlib, json, os
from ipa import ipa
HERE = os.path.dirname(os.path.abspath(__file__)); items = []
for f in sorted(glob.glob(os.path.join(HERE, "words", "c1-*.txt"))):
    for line in open(f, encoding="utf-8"):
        if not line.strip(): continue
        p = [x.strip() for x in line.split("|")]
        w, pos, ar, chunk, chunkAr, ex, exAr = p[:7]
        sound = p[7] if len(p) > 7 else ipa(w)
        if not sound: raise SystemExit("no pronunciation: " + w)
        items.append({"w": w, "l": "C1", "pos": pos, "ipa": sound, "ar": ar, "chunk": chunk, "chunkAr": chunkAr, "ex": ex, "exAr": exAr})
items.sort(key=lambda x: hashlib.sha256(x["w"].encode()).hexdigest())
with open(os.path.join(HERE, "../sources/words/c1.json"), "w", encoding="utf-8") as f:
    f.write('{"items":[\n' + ",\n".join(json.dumps(x, ensure_ascii=False) for x in items) + "\n]}\n")
print(len(items), "words")
