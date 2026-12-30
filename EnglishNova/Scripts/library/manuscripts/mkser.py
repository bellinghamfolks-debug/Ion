import json,glob,sys
from scr import *
LV={"s1":("A1",14,22,13),"s2":("A2",17,26,18),"s3":("B1",20,30,22),"s4":("B2",22,32,28)}
for f in sorted(glob.glob("seasons/*.txt")):
    s=f[-6:-4]; e=parse(f); L=LV[s]
    for d in e: uk(d); check(d,L[1],L[2],3,4,L[3])
    print(s,len(e))
    for h in (1,2):
        p=[{k:v for k,v in d.items() if k!="id"} for d in e[(h-1)*4:h*4]]
        if len(p)==4: json.dump({"doc":p,"log":[]},open(f"../final/seasons/{s}-{h}.json","w"),ensure_ascii=False,indent=1)
