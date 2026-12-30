"""Hand-written words the automatic drafting had silently lost: w|level|pos|ar|chunk|chunkAr|ex|exAr (IPA from cmudict, or add/ipa.txt)."""
import glob,re,zipfile
P=dict(n="noun",v="verb",a="adjective",r="adverb",u="number",i="interjection")
A=dict(AA="ɑ",AE="æ",AH="ʌ",AO="ɔ",AW="aʊ",AY="aɪ",B="b",CH="tʃ",D="d",DH="ð",EH="ɛ",ER="ɝ",EY="eɪ",F="f",G="ɡ",HH="h",IH="ɪ",IY="i",JH="dʒ",K="k",L="l",M="m",N="n",NG="ŋ",OW="oʊ",OY="ɔɪ",P="p",R="r",S="s",SH="ʃ",T="t",TH="θ",UH="ʊ",UW="u",V="v",W="w",Y="j",Z="z",ZH="ʒ")
V={k for k in A if A[k][0] in "ɑæʌɔaɛɝeɪioʊu"}
ON=set("p b t d k ɡ tʃ dʒ f v θ ð s z ʃ h m n l r j w pr br tr dr kr ɡr fr θr ʃr pl bl kl ɡl fl sl sp st sk sm sn sw tw kw skr str spr spl skw pj bj kj fj mj hj vj".split())
_D=None
def D():
    global _D
    if _D is None:
        z=zipfile.ZipFile(glob.glob("cmudict*.whl")[0]); _D={}
        for l in z.read([n for n in z.namelist() if n.endswith("cmudict.dict")][0]).decode().split("\n"):
            l=l.split("#")[0].split()
            if l and "(" not in l[0]: _D[l[0]]=l[1:]
    return _D
def ipa(w):
    p=D().get(w.lower())
    if not p: return None
    s=[(re.sub(r"\d","",x),x[-1] if x[-1].isdigit() else None) for x in p]
    v=[i for i,(a,b) in enumerate(s) if b is not None]; o=[]
    for a,b in s:
        t=A[a]
        if b=="0": t={"ʌ":"ə","ɝ":"ɚ"}.get(t,t)
        o.append(t)
    if len(v)>1:
        for n,i in enumerate(v):
            if s[i][1] in "12":
                j=i
                lo=v[n-1]+1 if n else 0
                while j>lo and "".join(o[j-1:i]) in ON: j-=1
                if n==0: j=0
                o[j]=("ˈ" if s[i][1]=="1" else "ˌ")+o[j]
    t="".join(o)
    t=re.sub("^ən(?=ˈ|ˌ|[a-zɑ-ʒ])",lambda m:"ʌn" if w[:2]=="un" else "ən",t)
    t=re.sub("^ˌ(ɪn|ɪm|ɛn|ɪz)(?=ˈ)",r"\1",t)
    t=re.sub("ɚ([ˈˌ]?)(?=[ɑæʌɔaɛɝeɪioʊuə])",r"ə\1r",t)
    return "/"+t+"/"
def load():
    H={}
    try: I=dict(l.strip().split("|") for l in open("add/ipa.txt",encoding="utf-8") if "|" in l)
    except FileNotFoundError: I={}
    out={}
    for f in sorted(glob.glob("add/[0-9]*.txt")):
        for l in open(f,encoding="utf-8"):
            x=l.strip().split("|")
            if "drop" in x or len(x)<8: continue
            w,L,p,ar,c,ca,e,ea=x
            assert w not in out,w
            out[w]=dict(w=w,l=L,pos=P[p],ipa=I.get(w) or ipa(w) or "?",ar=ar,chunk=c,chunkAr=ca,ex=e,exAr=ea)
    return out
if __name__=="__main__":
    import json,fixlib
    K,_,_=fixlib.load()
    bad=[(w,x["ipa"],ipa(w)) for w,x in K.items() if ipa(w) and ipa(w)!=x["ipa"]]
    print("agreement on the hand-checked set",1-len(bad)/len(K),bad[:25])
    C=json.load(open("/home/user/ion-en/EnglishNova/EnglishNova/Resources/Curriculum/curriculum.json"))
    cv={w["english"].lower() for l in C["levels"] for u in l["units"] for z in u["lessons"] for w in z["vocabulary"]}
    a=load(); print(len(a),"added; already there:",[w for w in a if w.lower() in cv or w in K])
    print("no ipa",[w for w in a if a[w]["ipa"]=="?"])
    print(" ".join(w+a[w]["ipa"] for w in a if a[w]["ipa"]!="?"))
