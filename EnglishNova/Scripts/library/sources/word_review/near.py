import json,re,collections
from fixlib import load
K,_,_=load()
C=json.load(open("/home/user/ion-en/EnglishNova/EnglishNova/Resources/Curriculum/curriculum.json"))
cv={w["english"].lower():w for l in C["levels"] for u in l["units"] for s in u["lessons"] for w in s["vocabulary"]}
print(len(cv),[ (w,w in cv,w in K) for w in "center centre favorite favourite color colour gray grey onward onwards fulfill fulfil".split()])
print("in both",[w for w in K if w in cv or K[w].get("w","").lower() in cv])
stop=set("the a an to of in on at is was were are and for my his her our we i he she it they you your this that with from be do not has have had by as so there".split())
S=[(w,{t[:6] for t in re.findall("[a-z]+",x["ex"].lower()) if t not in stop}) for w,x in K.items()]
inv=collections.defaultdict(list)
for i,(w,s) in enumerate(S):
    for t in s: inv[t].append(i)
P=[]
for i,(w,s) in enumerate(S):
    c=collections.Counter(j for t in s if len(inv[t])<120 for j in inv[t] if j>i)
    for j,n in c.items():
        if n>=2:
            k=len(s&S[j][1])/len(s|S[j][1])
            if k>=.45: P.append((round(k,2),w,S[j][0],K[w]["ex"],K[S[j][0]]["ex"]))
P.sort(reverse=True);print(len(P));[print(*p,sep=" | ") for p in P]
# plural/variants
print("variants",[(w,b) for w in K for b in [w[:-1],w[:-2],w[:-1]+"e"] if w.endswith(("s","ed","er","est")) and (b in K or b in cv) and len(b)>2])
