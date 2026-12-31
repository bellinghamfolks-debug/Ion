"""Lists lines whose last field (the reason) has no Arabic."""
import re,sys
for p in sys.argv[1:]:
    for n,l in enumerate(open(p),1):
        l=l.rstrip('\n')
        if l[:1] in '><!?' and not re.search('[\u0600-\u06ff]',l.rsplit('|',1)[-1]): print(p,n,l)
