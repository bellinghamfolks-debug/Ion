"""Applies hand-written fixes: 'word|field=value|field=value' or 'word|drop=reason'. Fields: l pos ipa ar chunk chunkAr ex exAr w."""
import json,glob,re
import re
KEEP=("غير رسمية","أمريكية","بريطانية","بريطاني","في الحديث اليومي","في الحديث العائلي","في مسابقة","الاسم الكامل")
MASDAR=dict(l.split("=") for l in open("masdar.txt").read().split("\n") if "=" in l)
VERB=re.compile(r"(go|take|get|make|have|put|play|use|wear|do|sign|join|give|see|win|visit|write|read|keep|open|build|buy|call|drive|draw|light|ride|send|set|enter|pay|cook|eat|drink|find|catch|watch|stay|face|bring|turn|carry|clean|cut|break|hold|fall|feel|create|tell|suffer|seek|show|provide|offer|reach|learn|run|leave|lose|pass|raise|chew|board|blow|need|ask|feed|protect|study|cast|gain|prevent|drop|order|look|undergo|become|speak|swallow|climb|adopt|share|save|say|chew|start|finish|follow|fight|wait|mail|download|cross|change|check|choose|conduct|cause|avoid|burn|remain|stop|quit|throw|pull|push|pick|collect|develop|discuss|express|fill|fix|gain|hang|hire|improve|issue|launch|lead|lift|listen|live|meet|move|obtain|place|plant|post|practice|pull|receive|reduce|remove|rent|replace|return|search|sell|serve|settle|sit|solve|spend|stick|store|strike|submit|support|switch|teach|think|travel|treat|try|update|walk|wash|weigh|work|achieve|add|attend|book|consult|consume|declare|deliver|deny|earn|enjoy|ensure|establish|exercise|explore|file|form|grow|handle|help|impose|install|invest|kick|kill|land|mark|measure|mention|obey|observe|overcome|perform|print|promote|reject|request|resist|resolve|score|seize|slip|smell|spread|squeeze|steal|stir|stretch|suggest|surf|sweep|tackle|test|tie|touch|trace|track|trim|violate|vote|waste|wipe|withdraw|wrap) ")
def polish(w,x,hand):
    import re
    if "ar" not in hand: x["ar"]=re.sub(r"\s*\((?!.*(?:%s))[^)]*\)"%"|".join(KEEP),"",x["ar"]).strip()
    a=x["chunkAr"].split(" ",1)
    if "chunkAr" not in hand and a[0] in MASDAR and len(a)>1 and (x["pos"]=="verb" and re.match(r"(?:%s)"%re.escape(w[:3]),x["chunk"]) or VERB.match(x["chunk"])): x["chunkAr"]=acc(("يفقد" if x["chunk"].startswith("lose") else MASDAR[a[0]])+" "+a[1])
PREP=set("في من إلى على عن مع ضد بين حول عبر دون بلا نحو تحت فوق خلف أمام قبل بعد حتى حسب داخل خارج أن بأن أنه كل لم لا كي أكثر جيدا هو هي ما نحن أي إلا بشدة سريعا مثل كلا كلتا بعض عند منذ قرب بأي غير خلال باستمرار بهدوء بشكل ثم".split())
def acc(s):
    t=s.split()
    if len(t)<2 or t[1] in PREP or (t[1][0]=='ب' and t[1] not in ('بيت','بلد')) or t[1] in ('كمتدرب','قرص','ملابس','بضائع') or t[1][0] in "بل" and len(t[1])>2 and t[1][1:3]=="ال" or t[1].startswith(("ال","لل","وال")): return s
    def ta(w):
        if re.search("[ةىاًٌٍ]$|ًا$|ات$|ها$|ك$|هم$|ه$|ون$|ين$",w): return w
        if w.endswith("ء"): return w+("ً" if w[-2]=="ا" else "ًا")
        return w+"ًا"
    if len(t)==2: t[1]=ta(t[1])
    elif len(t)==3 and not t[2].startswith(("ال","ب","ل")) and t[2] not in PREP and not t[1].endswith(("ة","ها","ك","ه")): t[1]=ta(t[1]); t[2]=ta(t[2])
    return " ".join(t)
def load():
    K=json.load(open("treated/state2.json")); led=[]
    import addlib; new=addlib.load(); K.update(new)
    for f in sorted(glob.glob("fix/*.txt")):
        for n,l in enumerate(open(f,encoding="utf-8"),1):
            l=l.strip()
            if not l or l[0]=="#": continue
            w,*p=l.split("|"); w=w.strip()
            if w not in K: print("UNKNOWN",f,n,w); continue
            for x in p:
                k,v=x.split("=",1); k=k.strip(); v=v.strip()
                assert k in("l","pos","ipa","ar","chunk","chunkAr","ex","exAr","drop","w"),(f,n,k)
                led.append((w,k,K[w].get(k),v)); K[w][k]=v
    import norm
    for x in K.values():
        x["ipa"]=norm.ipa(x["ipa"])
        for k in norm.AR: x[k]=norm.arabic(x[k],{})
    H={w:{"ar","chunkAr"} for w in new}
    for a,b,_,_ in led: H.setdefault(a,set()).add(b)
    for w,x in K.items(): polish(w,x,H.get(w,()))
    left={w:x["drop"] for w,x in K.items() if "drop" in x}
    return {w:x for w,x in K.items() if w not in left},left,led
if __name__=="__main__":
    K,left,led=load(); print(len(K),"kept",len(left),"dropped by hand",len(led),"changes")
