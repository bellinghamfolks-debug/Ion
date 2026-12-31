"""American pronunciations in the library's notation, from the open CMU dictionary (pip install cmudict).
    from ipa import ipa; ipa("in limbo")  →  /ɪn ˈlɪmboʊ/ ; None when a word is missing (give it by hand)."""
import cmudict, re
D=cmudict.dict()
V={'AA':'ɑ','AE':'æ','AH':'ʌ','AO':'ɔ','AW':'aʊ','AY':'aɪ','EH':'ɛ','ER':'ɝ','EY':'eɪ','IH':'ɪ','IY':'i','OW':'oʊ','OY':'ɔɪ','UH':'ʊ','UW':'u'}
C={'B':'b','CH':'tʃ','D':'d','DH':'ð','F':'f','G':'ɡ','HH':'h','JH':'dʒ','K':'k','L':'l','M':'m','N':'n','NG':'ŋ','P':'p','R':'r','S':'s','SH':'ʃ','T':'t','TH':'θ','V':'v','W':'w','Y':'j','Z':'z','ZH':'ʒ'}
ON={'pr','pl','br','bl','tr','dr','kr','kl','ɡr','ɡl','fr','fl','θr','ʃr','sp','st','sk','sm','sn','sl','sw','tw','dw','kw','ɡw','θw','spr','str','skr','spl','skw','pj','bj','kj','fj','mj','hj','vj','spj','skj'}
WEAK={'a':'ə','an':'ən','the':'ðə','of':'əv','to':'tə','and':'ənd','for':'fɚ','at':'ət','as':'əz','from':'frəm','your':'jɚ','or':'ɚ','that':'ðət','one\'s':'wʌnz','with':'wɪð'}
def conv(ph):
    s=[]
    for p in ph:
        if p[-1].isdigit():
            b,k=p[:-1],p[-1]; v=V[b]
            if b=='AH' and k=='0': v='ə'
            if b=='ER' and k=='0': v='ɚ'
            s.append((v,k))
        else: s.append((C[p],None))
    n=sum(k is not None for _,k in s); out=''; 
    if n==1: return ''.join(x for x,_ in s)
    marks={}
    for i,(x,k) in enumerate(s):
        if k in('1','2'):
            j=i; on=''
            while j>0 and s[j-1][1] is None and (on=='' or s[j-1][0]+on in ON) and s[j-1][0]!='ŋ': j-=1; on=s[j][0]+on
            if j>0 and s[j-1][1] is None and False: pass
            marks[j]='ˈ' if k=='1' else 'ˌ'
    out = ''.join(marks.get(i,'')+x for i,(x,k) in enumerate(s))
    return re.sub('^ɛ(?=[nm])', 'ɪ', out)
def ipa(w):
    parts=re.split(r'[\s-]+',w.lower()); r=[]
    for p in parts:
        if len(parts)>1 and p in WEAK: r.append(WEAK[p]); continue
        if p not in D: return None
        r.append(conv(D[p][0]))
    return '/'+' '.join(r)+'/'

# The dictionary's odd ones, words whose stress follows the part of speech used here, and strong endings.
FIXED = dict(x.split("=") for x in """camaraderie=ˌkɑməˈrɑdəri;add insult to injury=æd ˈɪnsʌlt tə ˈɪndʒəri;adversity=ədˈvɝsəti;audacious=ɔˈdeɪʃəs;articulate=ɑrˈtɪkjələt;authenticity=ˌɔθənˈtɪsəti
be that as it may=bi ðæt əz ɪt meɪ;bereaved=bɪˈrivd;capitulate=kəˈpɪtʃəˌleɪt;causality=kɔˈzæləti;caustic=ˈkɔstɪk;converse=kənˈvɝs;counterproductive=ˌkaʊntɚprəˈdʌktɪv;disproportionate=ˌdɪsprəˈpɔrʃənət
a foregone conclusion=ə ˈfɔrˌɡɔn kənˈkluʒən;forthcoming=ˌfɔrθˈkʌmɪŋ;illuminate=ɪˈluməˌneɪt;immaculate=ɪˈmækjələt;insidious=ɪnˈsɪdiəs;insinuate=ɪnˈsɪnjuˌeɪt;intermediary=ˌɪntɚˈmidiˌɛri
invigorate=ɪnˈvɪɡəˌreɪt;incongruous=ɪnˈkɑŋɡruəs;impartiality=ɪmˌpɑrʃiˈæləti;make headway=meɪk ˈhɛdˌweɪ;manifesto=ˌmænəˈfɛstoʊ;misconception=ˌmɪskənˈsɛpʃən;mundane=mʌnˈdeɪn;onerous=ˈɑnərəs
outweigh=ˌaʊtˈweɪ;offset=ˌɔfˈsɛt;override=ˌoʊvɚˈraɪd;overturn=ˌoʊvɚˈtɝn;overbearing=ˌoʊvɚˈbɛrɪŋ;overdue=ˌoʊvɚˈdu;long overdue=lɔŋ ˌoʊvɚˈdu;placate=ˈpleɪˌkeɪt;posthumous=ˈpɑstʃəməs
proficient=prəˈfɪʃənt;propensity=prəˈpɛnsəti;persevere=ˌpɝsəˈvɪr;radiant=ˈreɪdiənt;off the record=ɔf ðə ˈrɛkɚd;set the record straight=sɛt ðə ˈrɛkɚd streɪt;rub salt in the wound=rʌb sɔlt ɪn ðə wund
serendipity=ˌsɛrənˈdɪpəti;simulate=ˈsɪmjəˌleɪt;skepticism=ˈskɛptəˌsɪzəm;subordinate=səˈbɔrdənət;superfluous=suˈpɝfluəs;surcharge=ˈsɝˌtʃɑrdʒ;threshold=ˈθrɛʃˌhoʊld;torment=tɔrˈmɛnt
validate=ˈvæləˌdeɪt;vindicate=ˈvɪndəˌkeɪt;uproar=ˈʌpˌrɔr;under duress=ˈʌndɚ duˈrɛs;idiosyncrasy=ˌɪdiəˈsɪŋkrəsi;erroneous=ɪˈroʊniəs;estranged=ɪˈstreɪndʒd;extort=ɪkˈstɔrt;extravagant=ɪkˈstrævəɡənt
precarious=prɪˈkɛriəs;pristine=prɪˈstin;misgivings=ˌmɪsˈɡɪvɪŋz;transient=ˈtrænziənt;innocuous=ɪˈnɑkjuəs;exponential=ˌɛkspəˈnɛnʃəl;perpetuate=pɚˈpɛtʃuˌeɪt;move the goalposts=muv ðə ˈɡoʊlˌpoʊsts
auditory=ˈɔdəˌtɔri;foreclosure=fɔrˈkloʊʒɚ;illustrious=ɪˈlʌstriəs;privatize=ˈpraɪvəˌtaɪz;viability=ˌvaɪəˈbɪləti;procure=prəˈkjʊr;excerpt=ˈɛkˌsɝpt;sediment=ˈsɛdəmənt;proliferate=prəˈlɪfəˌreɪt;prolific=prəˈlɪfɪk""".replace("\n", ";").split(";"))
STRONG = {"fɚ": "fɔr", "tə": "tu", "frəm": "frʌm", "ət": "æt"}
_plain = ipa
def ipa(text):
    if text in FIXED: return "/" + FIXED[text] + "/"
    out = _plain(text)
    if not out: return out
    v = "[ɑæɛɪiouaeɔʊʌə]"
    out = re.sub("ˌ(ɪ[nmŋlr]?)ˈ", r"\1ˈ", out)                    # ˌɪnˈsaɪt → ɪnˈsaɪt
    out = re.sub("ɚ([ˈˌ])(?=" + v + ")", r"ə\1r", out)            # kɚˈɪzmə → kəˈrɪzmə
    if text.startswith(("un", "up")) and not text.startswith("until"): out = re.sub("^/ə(?=[np]ˈ)", "/ʌ", out)
    w = out.strip("/").split(" ")
    if len(w) > 1 and w[-1] in STRONG: w[-1] = STRONG[w[-1]]
    return "/" + " ".join(w) + "/"
