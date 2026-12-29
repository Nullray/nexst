from pathlib import Path
import csv,re
d=Path('build/timed_dma/sim')
rows=[]
for win,b,p in [(i,1,1) for i in (1,2,4,8,16)]+[(8,2,1),(16,2,1),(4,16,4),(16,1,16),(16,1,64)]:
    case=d/f'w{win}b{b}p{p}'
    log=(case/'run.log').read_text()
    assert '*** PASSED ***' in log and 'TEST_REPORT 131328 result=0' in log and 'NVME_DONE reads=1 commits=1 IRQ=3' in log
    def record(prefix):
        line,=[l for l in log.splitlines() if l.startswith(prefix)]
        return {k:int(v) for k,v in re.findall(r'(\w+)=(\d+)',line)}
    x=record('WRITER ')
    y=record('IO ')
    irq=record('NVME_CQ q=1 ')
    assert (x['window'],x['burst'],x['period'])==(win,b,p)
    assert x['beats']==128 and x['bursts']*b==128 and x['min_period']>=p and 1<=x['peak']<=win
    assert x['dispatch']==x['fetch']+1000<=x['first_w']<x['last_w']<x['last_b']<y['cq_ack']<irq['irq_cycle']
    assert y['last_ack']==x['last_b'] and y['first_ack']==x['first_b'] and y['irq_due']==irq['irq_cycle']
    with (case/'memory_stats0.csv').open() as f:
        mem=list(csv.DictReader(f))[-1]
    assert not int(mem['brespError']) and not int(mem['rrespError'])
    rows.append(dict(**x,span=x['last_b']-x['first_w'],fetch_irq=irq['irq_cycle']-x['fetch'],dram_writes=int(mem['totalWrites'])))
assert rows[4]['peak']==16
with (d/'results.csv').open('w') as f:
    w=csv.DictWriter(f,fieldnames=rows[0]);w.writeheader();w.writerows(rows)
for row in rows:print(*[row[k] for k in ('window','burst','period','peak','span','fetch_irq')])
