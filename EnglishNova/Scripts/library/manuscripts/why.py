"""python3 why.py file 12=النص 15=… : replaces the reason on those lines."""
import sys
p=sys.argv[1]; L=open(p).read().split('\n')
for a in sys.argv[2:]:
    n,w=a.split('=',1); L[int(n)-1]=L[int(n)-1].rsplit('|',1)[0]+'|'+w
open(p,'w').write('\n'.join(L))
