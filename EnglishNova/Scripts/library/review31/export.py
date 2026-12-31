import json,subprocess,collections
R='EnglishNova/EnglishNova/Resources/Library/';B=str(__import__('pathlib').Path(__file__).resolve().parents[4])+'/';D=__import__('sys').argv[1].rstrip('/')+'/'  # usage: export.py <output folder>
now=lambda f:json.load(open(B+R+f+'.json'))['items']
old=lambda f:{x.get('id') or x['w'] for x in json.loads(subprocess.run(['git','-C',B,'show','3c38a92:'+R+f+'.json'],capture_output=True,text=True).stdout)['items']}
new=lambda f:(lambda o:[x for x in now(f) if (x.get('id') or x['w']) not in o])(old(f))
N=dict(tr='ترجمة',say='قل في موقف',fix='تصحيح',re='تحويل',fill='إكمال',pt='علامات الترقيم')
seen=collections.defaultdict(set)
def note(k,x,known):
    e=set(x)-set(known)
    if e: seen[k]|=e
def quiz(Q,o,tag='س'):
    for i,q in enumerate(Q,1):
        note('quiz',q,('q','choices','answer','why','kind'))
        o.append(f"{tag}{i}: {q['q']}"); o+=[('   [الصحيح] ' if c==q['answer'] else '   ')+c for c in q['choices']]; o.append('   الشرح: '+q['why'])
def produce(T,o,tag='ت'):
    for i,t in enumerate(T,1):
        note('task',t,('kind','ask','given','answers','why'))
        o.append(f"{tag}{i} ({N[t['kind']]}): {t['ask']}"+(f" ← {t['given']}" if t['given'] else '')); o.append('   المقبول: '+' // '.join(t['answers'])); o.append('   التلميح: '+t['why'])
def head(x): return f"\n### [{x['id']}] ({x['level']}) {x['title']} | {x['titleAr']}"
words=lambda x:'كلمات: '+'، '.join(f"{w['en']} = {w['ar']}" for w in x['words'])
def piece(x,o):
    note('piece',x,('id','level','title','titleAr','goalAr','lines','phrases','roleplay','quiz','words','track'))
    o.append(head(x))
    if x.get('goalAr'): o.append('الهدف: '+x['goalAr'])
    for i,l in enumerate(x['lines'],1): o.append(f"{i}. {l['speaker']}: {l['text']} | {l['ar']}")
    for p in x.get('phrases') or []: o.append(f"عبارة: {p['en']} | {p['ar']}")
    if x.get('roleplay'): o.append('تعليمات تمثيل الموقف: '+x['roleplay'])
    quiz(x['quiz'],o); o.append(words(x))
def save(n,h,o):
    t=h+'\n'+'\n'.join(o)+'\n'; open(D+n,'w').write(t); print(n,len(t.encode())//1024,'KB',len(t),'chars')
o=[]
for x in now('grammar'):
    note('grammar',x,('id','level','title','titleAr','explain','forms','examples','mistakes','quiz','produce','later'))
    o.append(head(x)); o+=['شرح: '+e for e in x['explain']]; o+=[f"الصيغة: {f['form']} — {f['when']}" for f in x['forms']]
    o+=[f"مثال: {e['en']} | {e['ar']}" for e in x['examples']]; o+=[f"خطأ: {m['wrong']} ← صواب: {m['right']} — {m['whyAr']}" for m in x['mistakes']]
    quiz(x['quiz'],o); produce(x['produce'],o); produce(x.get('later') or [],o,'بعد أيام ت')
save('1-grammar.txt','الملف 1 من 6: القواعد (60 درسًا)',o)
o=['\n# دروس الكتابة (60 درسًا)']
for x in now('writing'):
    note('writing',x,('id','level','title','titleAr','goalAr','plan','phrases','good','weak','differences','produce','later','checks','task'))
    o+=[head(x),'الهدف: '+x['goalAr']]; o+=['خطة: '+p for p in x['plan']]; o+=[f"عبارة: {p['en']} | {p['ar']}" for p in x['phrases']]
    o+=['النموذج الجيد:']+x['good']+['النموذج الضعيف:']+x['weak']; o+=['الفرق: '+d for d in x['differences']]
    produce(x['produce'],o); produce(x.get('later') or [],o,'بعد أيام ت'); o.append('المهمة: '+x['task']); o+=['يفحص التطبيق: '+c['ar'] for c in x['checks']]
o.append('\n# مجموعات الإنتاج (30 مجموعة)')
for x in now('produce'):
    note('produce',x,('id','level','title','titleAr','produce','later')); o.append(head(x)); produce(x['produce'],o); produce(x.get('later') or [],o,'بعد أيام ت')
save('2-writing-and-production.txt','الملف 2 من 6: الكتابة والإنتاج',o)
o=['\n# المقالات (60 مقالًا)']
for x in now('articles'):
    note('article',x,('id','level','title','titleAr','area','paragraphs','quiz','words')); o.append(head(x)); 
    for i,p in enumerate(x['paragraphs'],1): o+=[f"فقرة {i}: {p['text']}",f"   ترجمتها: {p['ar']}"]
    quiz(x['quiz'],o); o.append(words(x))
o.append('\n# مقاطع الاستماع الواقعي (40 مقطعًا)')
for x in now('situations'): piece(x,o)
save('3-reading-and-listening.txt','الملف 3 من 6: القراءة والاستماع',o)
o=['\n# مواقف التكلم (80 موقفًا)']
for x in now('missions'):
    note('mission',x,('id','level','title','titleAr','area','goals','phrases','model','situation','role','opening'))
    o+=[head(x),'الموقف: '+x['situation']]; o+=['هدف: '+g for g in x['goals']]; o+=[f"عبارة: {p['en']} | {p['ar']}" for p in x['phrases']]
    o.append(f"يبدأ الطرف الآخر: {x['opening']['en']} | {x['opening']['ar']}"); o+=[f"جواب نموذجي {i}: {m['en']} | {m['ar']}" for i,m in enumerate(x['model'],1)]; o.append('تعليمات الطرف الآخر: '+x['role'])
o.append('\n# تدريب الأصوات داخل الجمل (20 تدريبًا)')
for x in now('drills'):
    note('drill',x,('id','title','titleAr','sentences','adviceAr')); o+=[f"\n### [{x['id']}] {x['title']} | {x['titleAr']}",'النصيحة: '+x['adviceAr']]; o+=[f"{i}. {s['en']} | {s['ar']}" for i,s in enumerate(x['sentences'],1)]
save('4-speaking-and-sounds.txt','الملف 4 من 6: التكلم والأصوات',o)
o=['\n# حلقات المستوى المتقدم (24 حلقة)']
for x in new('podcasts'): piece(x,o)
for n,f in (('الموسم الخامس من المسلسل','seasons'),('كتابان مسموعان','books')):
    o.append('\n# '+n)
    for b in new(f):
        o.append(f"\n## [{b['id']}] ({b['level']}) {b['title']} | {b['titleAr']}\nنبذة: {b['blurbAr']}")
        for x in b['parts']: piece(x,o)
o.append('\n# دروس العمل المتقدمة (10 دروس)')
for x in new('careers'): piece(x,o)
save('5-advanced-stories-and-work.txt','الملف 5 من 6: المستوى المتقدم: الحلقات والموسم والكتابان ودروس العمل',o)
W=new('words'); o=['\nالترتيب: الكلمة | نوعها | النطق | المعنى | العبارة = معناها | المثال = ترجمته']
o+=[f"{x['w']} | {x['pos']} | {x['ipa']} | {x['ar']} | {x['chunk']} = {x['chunkAr']} | {x['ex']} = {x['exAr']}" for x in W]
save('6-advanced-words.txt',f'الملف 6 من 6: كلمات المستوى المتقدم ({len(W)} كلمة وعبارة)',o)
print('fields not exported:',dict(seen))
