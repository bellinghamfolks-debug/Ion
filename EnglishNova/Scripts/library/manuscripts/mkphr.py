import re,json,glob,collections
sets=[];cur=None
for f in sorted(glob.glob("phrases/*.txt")):
    for l in open(f):
        l=l.rstrip("\n")
        if not l: continue
        if l[0]=="#":
            i,t,a=l[1:].strip().split("|"); cur=(i,{"title":t,"titleAr":a,"kind":i.split("-")[0],"items":[]}); sets.append(cur)
        else:
            e,ar,lv,ex,xa,n=l.split("|"); cur[1]["items"].append(dict(en=e,ar=ar,level=lv,ex=ex,exAr=xa,noteAr=n))
seen={};bad=0
W=lambda s:re.findall(r"[a-z']+",s.lower())
for i,d in sets:
    print(i,len(d["items"]),end="; ")
    for x in d["items"]:
        k=tuple(W(x["en"]))
        if k in seen: print("DUP",i,k,seen[k])
        seen[k]=i
        ew=W(x["ex"]); miss=[w for w in k if w not in ew and not any(e[:3]==w[:3] for e in ew)]
        if miss and not i.startswith("idiom-x"): print("\n MISS",i,x["en"],"|",x["ex"],miss)
    json.dump({"doc":d,"log":[]},open(f"../final/phrases/{i}.json","w"),ensure_ascii=False,indent=1)
xs=collections.Counter(x["ex"] for _,d in sets for x in d["items"]); print([k for k,v in xs.items() if v>1])
