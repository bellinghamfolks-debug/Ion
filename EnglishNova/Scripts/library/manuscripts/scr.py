"""@id|title|titleAr[|goalAr]  /  =Name:voice, Name:voice  /  Name: text | ar  /  *phrase|ar  />roleplay  /?q|right|wrong|wrong|why  /+word|ar"""
import re,json,sys,collections
V={"usf":"us-female","usm":"us-male","ukf":"uk-female","ukm":"uk-male","yf":"young-female","ym":"young-male","n":"narrator"}
AR=re.compile("[\u0600-\u06FF]")
W=lambda s:re.findall(r"[a-z0-9']+",s.lower().replace("’","'"))
STOCK=re.compile(r"^(exactly|absolutely|definitely|right|sure|of course|great|wow|really)\b[.!,?]",re.I)
def parse(path,choices=3):
    out=[];cur=None;v={}
    for n,l in enumerate(open(path,encoding="utf-8"),1):
        l=l.strip()
        if not l: continue
        p=[x.strip() for x in l[1:].split("|")]
        try:
            if l[0]=="@": cur={"id":p[0],"title":p[1],"titleAr":p[2],"lines":[],"quiz":[],"words":[]}; out.append(cur); v={}; 
            if l[0]=="@" and len(p)>3: cur["goalAr"]=p[3]; cur["phrases"]=[]
            if l[0]=="@": continue
            if l[0]=="=": v={a.split(":")[0].strip():V[a.split(":")[1].strip()] for a in l[1:].split(",")}
            elif l[0]=="*": cur["phrases"].append({"en":p[0],"ar":p[1]})
            elif l[0]==">": cur["roleplay"]=l[1:].strip()
            elif l[0]=="?":
                assert len(p)==choices+2,"parts"; cur["quiz"].append({"q":p[0],"choices":p[1:-1],"answer":p[1],"why":p[-1]})
            elif l[0]=="+": cur["words"].append({"en":p[0],"ar":p[1]})
            else:
                sp,rest=l.split(":",1); t,a=[x.strip() for x in rest.split("|")]; assert sp in v,"speaker "+sp; assert AR.search(a) and not AR.search(t)
                cur["lines"].append({"speaker":sp,"voice":v[sp],"text":t,"ar":a})
        except Exception as e: sys.exit(f"{path}:{n}: {e!r}: {l[:90]}")
    return out
def check(d,lo,hi,nq,nw,wmax):
    i=d["id"];b=[]
    n=len(d["lines"])
    if not lo<=n<=hi: b.append(f"lines {n}")
    if len(d["quiz"])!=nq: b.append(f"quiz {len(d['quiz'])}")
    if len(d["words"])<nw: b.append(f"words {len(d['words'])}")
    text=" "+" ".join(" ".join(W(x["text"])) for x in d["lines"])+" "
    for w in d["words"]+d.get("phrases",[]):
        if " "+" ".join(W(w["en"]))+" " not in text: b.append("not said: "+w["en"])
    for x in d["lines"]:
        for s in re.split(r"(?<=[.!?])\s+",x["text"]):
            if len(W(s))>wmax: b.append(f"long {len(W(s))}: {s}")
    if sum(bool(STOCK.match(x["text"])) for x in d["lines"])>1: b.append("stock replies")
    if sum(x["text"].startswith("So") for x in d["lines"])>2: b.append("So")
    if len(d["quiz"])>2 and all(len(q["answer"])==max(map(len,q["choices"])) for q in d["quiz"]): b.append("answer always longest")
    for q in d["quiz"]:
        if not AR.search(q["why"]) or len(set(q["choices"]))<len(q["choices"]): b.append("quiz "+q["q"])
    if b: print(i,b)
    return d
UK=re.compile(r"\b(\w*(?:colour|favour|neighbour|honour|labour|behaviour|humour|rumour|flavour|harbour)\w*|centre|theatre|metres?|\w+metres?|litres?|grey|travell\w+|cancell(?:ed|ing)|\w+(?:ise|ised|ising|isation)|programme|cheque|tyre|pyjamas|jewellery|practise\w*|licence|defence|kerb|plough|storey|mum|per cent|learnt|dreamt|burnt|spelt)\b",re.I)
OK={"unwise","rised","sunrise","likewise","otherwise","rise","wise","noise","promise","promised","surprise","surprised","surprising","exercise","advise","advised","raise","raised","raising","otherwise","rising","praise","praised","praising","precise","disguise","disguised","cruise","revise","revised","advertise","advertising","advertised","franchise","likewise","concise","compromise","compromised","poised","arise","demise","expertise","supervise","supervised","improvise","improvised","televised","promising","exercising","advising","improvising","compromising","cruising","bruise","bruised","merchandise"}
def uk(d):
    for x in d["lines"]:
        for m in UK.findall(x["text"]):
            if m.lower() not in OK: print(d["id"],"UK:",m)
