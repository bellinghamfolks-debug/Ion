import json,glob
from scr import *
LV={"b01":(12,20,13),"b02":(12,20,13),"b03":(14,24,18),"b04":(14,24,18),"b05":(17,28,23),"b06":(17,28,23),"b07":(15,32,29),"b08":(15,32,29),"b09":(15,34,33),"b10":(16,34,33)}
for f in sorted(glob.glob("books/b*.txt")):
    b=f[-7:-4]; t=open(f,encoding="utf-8").read(); h,body=t.split("\n",1); T=[x.strip() for x in h[1:].split("|")]
    open("/tmp/_b.txt","w").write(body); e=parse("/tmp/_b.txt"); L=LV[b]
    for d in e: uk(d); check(d,L[0],L[1],3,4,L[2])
    print(b,len(e))
    if len(e)==6: json.dump({"doc":{"title":T[0],"titleAr":T[1],"blurbAr":T[2],"chapters":[{k:v for k,v in d.items() if k!="id"} for d in e]},"log":[]},open(f"../final/books/{b}.json","w"),ensure_ascii=False,indent=1)
