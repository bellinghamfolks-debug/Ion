import json,glob
from scr import *
LV={"A1":(12,20,11),"A2":(14,24,15),"B1":(16,28,21),"B2":(16,30,27),"C1":(16,32,33)}
n=0
for f in sorted(glob.glob("podcasts/*.txt")):
    for d in parse(f):
        L=LV[d["id"][:2]]; uk(d); check(d,L[0],L[1],3,4,L[2]); n+=1
        json.dump({"doc":{k:v for k,v in d.items() if k!="id"},"log":[]},open(f"../final/podcasts/{d['id']}.json","w"),ensure_ascii=False,indent=1)
print(n)
