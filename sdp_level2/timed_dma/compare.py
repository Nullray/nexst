"""Paired effects. Each boot gets one median of three within-block differences."""
import csv,statistics as st,sys
from pathlib import Path
from plan import matrix
def contrasts():
    def label(q,a,w,b=1,s=30000,p=1,h=0):
        return f'q{q}_a{a}_s{s}_w{w}_b{b}_p{p}_h{h}'
    for q,a in [(1,1),(4,1),(4,4),(16,1),(16,16)]:
        yield 'window',label(q,a,16),label(q,a,1)
        yield 'burst',label(q,a,16,2),label(q,a,16)
    for q in (4,16):
        for w,b in [(1,1),(16,1),(16,2)]:
            yield 'submission_batch',label(q,q,w,b),label(q,1,w,b)
        yield 'window_long_service',label(q,q,16,s=1000000),label(q,q,1,s=1000000)
    for p in (4,16,64,256):
        yield 'pacing',label(1,1,16,p=p),label(1,1,16)
    yield 'physical_wait',label(1,1,16,h=1000),label(1,1,16)

def compare(boots,stream):
    if len(boots)!=3 or len(set(x.name for x in boots))!=3:raise ValueError('need 3 distinct boots')
    tables=[]
    for root in boots:
        for file in ('software.sha256','hardware.sha256'):
            if (root/file).read_bytes()!=(boots[0]/file).read_bytes():raise ValueError('mixed builds')
        if (root/'exit').read_text().strip()!='0':raise ValueError('failed run')
        with (root/'recheck/runs.csv').open() as f: rows=list(csv.DictReader(f))
        if [x['profile'] for x in rows]!=[n for n,_ in matrix('timed')]:raise ValueError('wrong run order')
        tables.append({r['profile']:r for r in rows})
    w=csv.writer(stream)
    w.writerow(['factor','test','reference','metric',*[b.name for b in boots],'median_delta'])
    tests=[(factor,a,b,None,None) for factor,a,b in contrasts()]
    for q in (4,16):
        def key(batch,win):return f'q{q}_a{batch}_s30000_w{win}_b1_p1_h0'
        tests.append(('batch_x_window',key(q,16),key(1,16),key(q,1),key(1,1)))
    for factor,a,b,c,e in tests:
        for k in ('iops','slat_us','clat_us','lat_us','cpu_sys','ctx','sq_writes','cq_writes','guest_irqs',
                  'max_sq_batch','max_cq_batch','peak_doorbell_to_head','peak_fetch_to_cq','peak_axi',
                  'median_sq_wait','median_queue','median_to_data','median_payload','median_cq_write',
                  'median_irq_offset','median_head_delay','median_residence'):
            def delta(t,i):
                def val(label):return float(t[f'b{i}_{label}'][k])
                return val(a)-val(b)-(val(c)-val(e) if c else 0)
            d=[st.median(delta(t,i) for i in (1,2,3)) for t in tables]
            w.writerow([factor,a if not c else f'{a} minus {b}',b if not c else f'{c} minus {e}',k,*d,st.median(d)])
if __name__=='__main__':compare([Path(x) for x in sys.argv[1:]],sys.stdout)
