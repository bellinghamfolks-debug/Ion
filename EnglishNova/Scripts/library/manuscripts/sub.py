"""sub.py file  — reads 'old ⇒ new' lines from stdin; every old text must occur once."""
import sys
p=sys.argv[1]; t=open(p,encoding='utf-8').read(); bad=0
for l in sys.stdin.read().split('\n'):
    if '⇒' not in l: continue
    a,b=(x.strip() for x in l.split('⇒',1))
    if t.count(a)!=1: print('!',t.count(a),a); bad=1; continue
    t=t.replace(a,b)
open(p,'w',encoding='utf-8').write(t); sys.exit(bad)
