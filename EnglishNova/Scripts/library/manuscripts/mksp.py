import json
cur=None;o={}
for l in open("speech.txt"):
    l=l.strip()
    if not l: continue
    if l[0]=="#": i,t,a,n=l[2:].split("|"); cur=o[i]={"title":t,"titleAr":a,"introAr":n,"items":[]}
    else:
        f,q,a,t=l.split("|"); cur["items"].append(dict(full=f,fast=q,ar=a,tipAr=t))
for i,d in o.items(): print(i,len(d["items"])); json.dump({"doc":d,"log":[]},open(f"../final/speech/{i}.json","w"),ensure_ascii=False,indent=1)
