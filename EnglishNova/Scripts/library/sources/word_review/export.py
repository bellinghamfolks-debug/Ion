import json,fixlib
from wordfreq import zipf_frequency as z
K,left,led=fixlib.load(); out=[]
F=("w","l","pos","ipa","ar","chunk","chunkAr","ex","exAr")
for w,x in K.items():
    assert all(str(x.get(k,"")).strip() for k in F),(w,x)
    out.append({k:x[k].strip() for k in F})
out.sort(key=lambda x:-z(x["w"],"en"))
json.dump(out,open("treated/words.json","w"),ensure_ascii=False,indent=0)
json.dump({"items":out},open("final/words/000.json","w"),ensure_ascii=False)
json.dump({**json.load(open("treated/left1.json")),**left},open("treated/left_final.json","w"),ensure_ascii=False,indent=0)
print(len(out),len({x["w"].lower() for x in out}),len(left))
