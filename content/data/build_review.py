#!/usr/bin/env python3
"""Builds the file handed to the religious reviewer: docs/review/religious-review.html.

Every adhkar and dua text with its source, count and note, every step of the guides, and every
sentence about rulings in the interface, each with a box for "correct" and a line for a correction.
It opens in any browser, prints cleanly, and is read in order by a screen reader.

  python3 content/data/build_review.py           write it
  python3 content/data/build_review.py --check   fail if it is out of date
"""
import html
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
CONTENT = ROOT / "ios" / "Mihrab" / "Resources" / "Content"
OUT = ROOT / "docs" / "review" / "religious-review.html"
# Interface sentences that state a ruling, a virtue or a time of worship.
RULINGS = re.compile(r"^(ramadan|zakat|travel|hajj|occasion|recite\.limits|meaning\.(order|footer)|ask\.footer|hadithCheck\.(footer|notFound)|calendar|asr|highLat|prayer\.(midnight|tahajjud|lastThird)|notif\.(fast|qadr|lastThird|suhoor|kahf|jumuah))")


def e(text):
    return html.escape(str(text or ""))


def titles():
    out = {}
    for path in sorted((ROOT / "ios" / "Scripts" / "l10n").glob("part*.tsv")):
        for line in path.read_text(encoding="utf-8").splitlines():
            parts = line.split("\t")
            if len(parts) == 3 and not line.startswith("#"):
                out[parts[0]] = parts[1]
    return out


def main():
    strings = titles()
    n = 0
    rows = []

    def item(ref, body):
        nonlocal n
        n += 1
        rows.append(f'<article id="{e(ref)}"><h3>{n}. <small>{e(ref)}</small></h3>{body}'
                    f'<p class="mark"><label><input type="checkbox"> صحيح</label> <span>التصحيح: ______________________________________</span></p></article>')

    def verse(q):
        return f"سورة {q['surah']}، الآيات {q['from']} إلى {q['to']} (النص من المصحف)"

    for name, heading in (("adhkar.json", "الأذكار"), ("duas.json", "الأدعية")):
        data = json.loads((CONTENT / name).read_text(encoding="utf-8"))
        rows.append(f"<h1>{heading}</h1>")
        for c in data["categories"]:
            rows.append(f"<h2>{e(strings.get(c['titleKey'], c['id']))}</h2>")
            for i in c["items"]:
                if i.get("parts"):
                    text = "".join(f"<p class='text'>{e(p['text']) if 'text' in p else e(verse(p['quran']))}</p>" for p in i["parts"])
                elif i["type"] == "quran":
                    text = f"<p class='text'>{e(verse(i['quran']))}</p>"
                else:
                    text = f"<p class='text'>{e(i['text'])}</p>"
                note = f"<p>الملاحظة: {e(i['note'])}</p>" if i.get("note") else ""
                item(i["id"], f"{text}<p>المرجع: {e(i['source'])}. التكرار: {i['repeat']}.</p>{note}")
    guides = json.loads((CONTENT / "guides.json").read_text(encoding="utf-8"))
    rows.append("<h1>الأدلة: الحج والعمرة والعيد والعشر والسفر</h1>")
    for g in guides["guides"]:
        rows.append(f"<h2>{e(g['title']['ar'])}</h2>")
        for key in ("intro", "notice"):
            if g.get(key):
                item(f"{g['id']}.{key}", f"<p class='text'>{e(g[key]['ar'])}</p>")
        for s in g["sections"]:
            for i in s["items"]:
                body = f"<p class='text'>{e(s['title']['ar'])}: {e(i['title']['ar'])}</p>"
                if i.get("body"):
                    body += f"<p>{e(i['body']['ar'])}</p>"
                if i.get("source"):
                    body += f"<p>المرجع: {e(i['source']['ar'])}</p>"
                if i.get("quran"):
                    body += f"<p>{e(verse(i['quran']))}</p>"
                if i.get("duas"):
                    body += f"<p>الأدعية المعروضة معها: {e('، '.join(i['duas']))}</p>"
                item(f"{g['id']}.{i['id']}", body)
    rows.append("<h1>عبارات الواجهة المتعلقة بالأحكام والمواقيت</h1>")
    for key in sorted(k for k in strings if RULINGS.match(k)):
        if len(strings[key].split()) >= 4:
            item(key, f"<p class='text'>{e(strings[key])}</p>")

    page = f"""<!doctype html>
<html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>محراب: ملف المراجعة الشرعية</title>
<style>
body{{font:18px/1.9 "Noto Naskh Arabic","Geeza Pro",serif;max-width:820px;margin:auto;padding:24px;color:#13222d;background:#fff}}
h1{{border-bottom:3px double #1d4b8f;margin-top:56px}} h2{{color:#1d4b8f;margin-top:36px}} h3{{margin:0;font-size:16px}} small{{color:#4a5b65;font-weight:400}}
article{{border-bottom:1px solid #cfd6cf;padding:16px 0;break-inside:avoid}} .text{{font-size:22px;margin:6px 0}} p{{margin:4px 0}} .mark{{margin-top:10px}} .mark span{{margin-inline-start:24px;color:#4a5b65}}
input{{width:20px;height:20px;vertical-align:middle}}
</style></head><body>
<h1>محراب: ملف المراجعة الشرعية</h1>
<p>هذا كل ما يعرضه التطبيق من نصوص شرعية كتبها أو اختارها فريق التطبيق، وعدد بنوده {n}. لا يدخل فيه نص المصحف (من مشروع تنزيل)، ولا التفاسير والتراجم (من QuranEnc)، ولا الأحاديث ودرجاتها (من HadeethEnc)، لأنها تُعرض كما هي من مصادرها.</p>
<p>المطلوب في كل بند: صحة اللفظ والتشكيل، وصحة العزو، وصحة الوقت أو العدد أو الحكم المذكور. ضع علامة «صحيح» أو اكتب التصحيح. رقم البند ورمزه يكفيان للإشارة إليه.</p>
<p>اسم المراجع: ____________________ الصفة: ____________________ التاريخ: ____________________ التوقيع: ____________________</p>
{chr(10).join(rows)}
</body></html>
"""
    if "--check" in sys.argv:
        ok = OUT.exists() and OUT.read_text(encoding="utf-8") == page
        print("review file: OK" if ok else "review file is out of date — run content/data/build_review.py")
        return 0 if ok else 1
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(page, encoding="utf-8")
    print("wrote", n, "items to", OUT.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
