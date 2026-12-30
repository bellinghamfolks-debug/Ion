"""@f1-reading1|title  then P: paragraph lines, then ?q|right|w|w|w|why ;  structure/analysis: only ? ;  listening: #title, =voices, lines, ?"""
import sys,json,glob
from scr import *
def go(path):
    docs={};k=None;part=None;v={}
    for n,l in enumerate(open(path,encoding="utf-8"),1):
        l=l.strip()
        if not l: continue
        try:
            if l[0]=="@":
                a=l[1:].split("|"); k=a[0]; part=None
                d=docs[k]={"title":a[1],"passage":"","quiz":[]} if "reading" in k else {"parts":[]} if "listening" in k else {"quiz":[]}
            elif l[0]=="#": part={"title":l[1:].strip(),"lines":[],"quiz":[]}; d["parts"].append(part)
            elif l[0]=="=": v={a.split(":")[0].strip():V[a.split(":")[1].strip()] for a in l[1:].split(",")}
            elif l.startswith("P: "): d["passage"]+=("\n" if d["passage"] else "")+l[3:]
            elif l[0]=="?":
                p=[x.strip() for x in l[1:].split("|")]; assert len(p)==6,len(p)
                (part or d)["quiz"].append({"q":p[0],"choices":p[1:5],"answer":p[1],"why":p[5]})
                assert len({c.lower() for c in p[1:5]})==4 and AR.search(p[5])
            else:
                sp,r=l.split(":",1); t,a=[x.strip() for x in r.split("|")]; part["lines"].append({"speaker":sp,"voice":v[sp],"text":t,"ar":a})
        except Exception as e: sys.exit(f"{path}:{n} {e!r} {l[:80]}")
    for k,d in docs.items():
        b=[]
        want=10 if "reading" in k or "analysis" in k else 15 if "structure" in k else 0
        if want and len(d["quiz"])!=want: b.append(f"q {len(d['quiz'])}")
        if "reading" in k: b.append(f"words {len(W(d['passage']))}")
        if "structure" in k: b+=[x["q"] for x in d["quiz"] if "____" not in x["q"]]
        if "listening" in k: b+=[f"{p['title']} {len(p['lines'])} {len(p['quiz'])}" for p in d["parts"] if len(p["quiz"])!=4 or not 5<=len(p["lines"])<=10]+[len(d["parts"])]
        qs=d.get("quiz") or [q for p in d["parts"] for q in p["quiz"]]
        lg=sum(len(q["answer"])==max(map(len,q["choices"])) and sorted(map(len,q["choices"]))[-2]<len(q["answer"]) for q in qs)
        if lg>len(qs)*.45: b.append(f"longest {lg}/{len(qs)}")
        for q in qs:
            if any(c.lower() in OK for c in []): pass
        for m in UK.findall(json.dumps(d)): 
            if m.lower() not in OK: b.append("UK "+m)
        print(k,b); json.dump({"doc":d,"log":[]},open(f"../final/step/{k}.json","w"),ensure_ascii=False,indent=1)
for f in sorted(glob.glob("step/*.txt")): go(f)
