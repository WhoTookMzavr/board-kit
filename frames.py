import sys,time,os
from pathlib import Path
p=Path('/run/board-stream/frame')
last=0
for line in sys.stdin:
    key,_,value=line.partition('=')
    if key!='frame' or not value.strip().isdigit(): continue
    n=int(value)
    if n<=last: continue
    last=n
    try:
        tmp=p.with_suffix('.'+str(os.getpid()))
        tmp.write_text('%d %.3f'%(n,time.monotonic()))
        tmp.replace(p)
    except OSError:
        pass
