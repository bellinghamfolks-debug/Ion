import re,json,collections,sys
from fixlib import load,MASDAR,VERB
K,left,led=load()
C=json.load(open("/home/user/ion-en/EnglishNova/EnglishNova/Resources/Curriculum/curriculum.json"))
def strip(s): return re.sub("[ًٌٍَُِّْـ]","",s)
def pr(t,l,n=60):
    print("==",t,len(l)); print("\n".join(map(str,l[:n])))
N=int(sys.argv[1]) if len(sys.argv)>1 else 40
def stem(w):
    irr=json.load(open("/home/user/ion-en/EnglishNova/Scripts/library/irregular.json"))
    return irr
irr=stem(0)
def has(w,s):
    s=s.lower(); w=w.lower()
    if re.search(r"\b"+re.escape(w),s): return True
    f=[w[:-1]+"i",w[:-1]+"ing",w[:-1]+"ed"] 
    if w[-1] in "ey" and any(re.search(r"\b"+re.escape(x),s) for x in f): return True
    v=irr.get(w,[]) if isinstance(irr,dict) else []
    return any(re.search(r"\b"+re.escape(x),s) for x in (v if isinstance(v,list) else [v]))
pr("chunk no word",[(w,x["chunk"]) for w,x in K.items() if not has(w,x["chunk"])],N)
pr("ex no word",[(w,x["ex"]) for w,x in K.items() if not has(w,x["ex"])],N)
pr("masdar vs verb",[(w,x["chunk"],x["chunkAr"]) for w,x in K.items() if VERB.match(x["chunk"]+" ") and not re.match("(لا )?[يتنأ]",strip(x["chunkAr"]))],N)
pr("masdar verb-pos",[(w,x["chunk"],x["chunkAr"]) for w,x in K.items() if x["pos"]=="verb" and x["chunk"].lower().startswith(w[:3]) and not re.match("(لا )?[يتنأ]",strip(x["chunkAr"])) and not VERB.match(x["chunk"]+" ")],N)
b=collections.defaultdict(list)
for w,x in K.items(): b[x["chunk"].lower()].append(w)
pr("dup chunk",[(c,v) for c,v in b.items() if len(v)>1],N)
b=collections.defaultdict(list)
for w,x in K.items(): b[x["ex"].lower()].append(w)
pr("dup ex",[(c,v) for c,v in b.items() if len(v)>1],N)
b=collections.defaultdict(list)
for w,x in K.items(): b[(strip(x["ar"]),x["pos"])].append(w)
pr("twins",[(c,v) for c,v in b.items() if len(v)>1],N*8)
pr("dual/tanween",[(w,f,m.group()) for w,x in K.items() for f in("chunkAr","exAr") for m in re.finditer(r"\S+ًا (?:ال\S+|\S+(?:نا|كم|هم|ها)\b)",x[f]) if re.search("ًا (ال|درو)",m.group())],N)
pr("إذا تم",[(w,x["exAr"]) for w,x in K.items() if re.search(r"\b(تم|يتم|تمت|ستتم|سيتم) ",x["exAr"])],N)
pr("latin in ar",[(w,x) for w,x in K.items() if re.search("[A-Za-z]",x["ar"]+x["chunkAr"]+x["exAr"])],N)
pr("long ar",[(w,x["ar"]) for w,x in K.items() if len(x["ar"].split())>5],N)
pr("long ex",[(w,x["l"],x["ex"]) for w,x in K.items() if len(x["ex"].split())>{"A1":10,"A2":12,"B1":14,"B2":15,"C1":17,"C2":17}[x["l"]]],N)
o=collections.Counter(" ".join(x["ex"].split()[:2]) for x in K.values()); print("== openings",o.most_common(45))
n=collections.Counter(m for x in K.values() for m in re.findall(r"(?<!^)\b[A-Z][a-z]{2,}\b|^(?:[A-Z][a-z]+)",x["ex"])); print("== names",[(a,c) for a,c in n.most_common(200) if a not in("The","She","Our","His","Her","They","You","This","My","Please")][:120])
print(collections.Counter(x["l"] for x in K.values()),collections.Counter(x["pos"] for x in K.values()))
