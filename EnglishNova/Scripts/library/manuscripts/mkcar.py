import json,sys,glob
from scr import *
L=lambda i:"A2" if int(i[-2:])<5 else "B1" if int(i[-2:])<9 else "B2"
n=0
for f in sorted(glob.glob("careers/*.txt")):
    for d in parse(f):
        i=d["id"]; uk(d); check(d,12,18,4,8,{"A2":15,"B1":20,"B2":24}[L(i)])
        if len(d["phrases"])<8 or "roleplay" not in d: print(i,"phrases",len(d["phrases"]))
        json.dump({"doc":{k:v for k,v in d.items() if k!="id"},"log":[]},open(f"../final/careers/{i}.json","w"),ensure_ascii=False,indent=1); n+=1
print(n)
