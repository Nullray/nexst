"""Check Linux, controller, bridge, DMA and compare guest and host hashes."""
from pathlib import Path
import sys,statistics as st,csv,re
sys.path.insert(0,str(Path(__file__).resolve().parent))
from verify132 import need,verify,records,save
from plan import matrix

def doorbells(part,kind):
    entries=records(part,kind+' ')
    stamps=[]
    for e in entries:
        need(0<=e['n']<e['depth']<=64 and e['slot']<e['depth'],'ring bounds')
        stamps.extend([e['t']]*e['n'])
    need(len(stamps)==32 and stamps==sorted(stamps),kind+' count/order')
    return stamps,len(entries),max(x['n'] for x in entries)

def analyze(root):
    plan=dict(matrix('timed'))
    runs=verify(root,30,plan={k:v[:5] for k,v in plan.items()})
    text=(root/'console.log').read_text(errors='replace').replace('\r','')
    host=re.findall('HOST_REGION ([0-9a-f]{64})',text)
    need('SDP_NOMERGES 2' in text and len(host)==1 and host==re.findall('SDP_REGION ([0-9a-f]{64})',text),'region hash or nomerges')
    with (root/'io.csv').open() as f:
        data=[{k:int(v) if k!='profile' else v for k,v in x.items()} for x in csv.DictReader(f)]
    rows=[]
    for r in runs:
        name=r['profile']
        part=text.split('SDP_CASE_BEGIN '+name+'\n')[1].split('SDP_CASE_END '+name+'\n')[0]
        svc,_,irq,us,_,window,burst,period=plan[name]
        batch=int(name.split('_')[2][1:])
        need(f'SDP_BATCH {batch}\n' in part and records(part,'CONTROL ')==[dict(sleep_us=us,defer=0)],name+' settings')
        submit,sqs,sqb=doorbells(part,'SQ_TAIL')
        consume,cqs,cqb=doorbells(part,'CQ_HEAD')
        writers=records(part,'WRITER ')
        freezes=records(part,'FREEZE ')
        group=[x for x in data if x['profile']==name]
        need(len(writers)==len(freezes)==len(group)==32,name+' records')
        pending=peak=0
        for _,op in sorted([(t,1) for t in submit]+[(t,-1) for t in consume]):
            pending+=op
            peak=max(peak,pending)
        rate=re.search(r'\bread: IOPS=([0-9.]+)([kK]?),',part)
        cpu=re.search(r'cpu\s*: usr=([0-9.]+)%, sys=([0-9.]+)%, ctx=(\d+)',part)
        need(rate and cpu,name+' missing fio stats')
        r.update(batch=batch,window=window,burst=burst,period=period,sleep_us=us,
                 iops=round(float(rate[1])*(1000 if rate[2] else 1)),
                 cpu_usr=cpu[1],cpu_sys=cpu[2],ctx=cpu[3],sq_writes=sqs,cq_writes=cqs,
                 max_sq_batch=sqb,max_cq_batch=cqb,peak_doorbell_to_head=peak)
        for col in ['slat','clat','lat']:
            match=re.search(r'^\s*'+col+r' \((nsec|usec|msec|sec)\):.*?avg=\s*([0-9.]+)',part,re.M)
            need(match,name+' missing '+col)
            r[col+'_us']=float(match[2])*dict(nsec=.001,usec=1,msec=1000,sec=1e6)[match[1]]
        current=[]
        # One active payload owner and uniform service in a case guarantee FIFO CQ.
        for i,(x,w,f) in enumerate(zip(group,writers,freezes)):
            need(x['fetch']==w['fetch']==f['fetch'] and x['cid']==w['cid']==f['cid']
                and f['lba']==x['lba'] and f['submit']==x['fetch'],name+' mismatched trace')
            need(f['t0']==f['t1']==f['t2'] and f['h0']<f['h1']<f['h2'] and
                 f['sleep_ns']>=1000*us and f['physical_ns']>=x['host_ns'],name+' time leak')
            need(submit[i]<=x['fetch']<=x['due']<=w['dispatch']<=min(w['first_aw'],w['first_w'])
                 and w['first_w']<=w['last_w']<w['last_b']==x['last_ack']<x['cq_ack']<=consume[i]
                 and max(w['first_w'],w['first_aw'])<w['first_b']==x['first_ack'],name+' ordering')
            need((w['window'],w['burst'],w['period'])==(window,burst,period) and
                w['beats']==x['beats'] and w['min_period']>=period and
                0<w['peak']<=min(window,w['bursts']) and w['bursts']<=w['beats']<=w['bursts']*burst,name+' limits')
            current.append(dict(**x,**{k:v for k,v in w.items() if k not in x},
                submit=submit[i],consume=consume[i],target_progress=f['t2']-f['t0'],host_progress=f['h2']-f['h0'],
                sq_wait=x['fetch']-submit[i],queue=w['dispatch']-x['due'],to_data=w['first_w']-w['dispatch'],
                payload=w['last_b']-w['first_w'],cq_write=x['cq_ack']-w['last_b'],
                irq_offset=x['notify']-x['cq_ack'],head_delay=consume[i]-x['cq_ack'],
                residence=consume[i]-submit[i]))
        rows.extend(current)
        for k in ['peak','bursts','sq_wait','queue','to_data','payload','cq_write','irq_offset','head_delay','residence']:
            r['median_'+k]=st.median(x[k] for x in current)
        r['peak_axi']=max(x['peak'] for x in current)
    save(root/'timed_io.csv',rows)
    save(root/'runs.csv',runs)
    summary=[]
    for label in sorted({x['profile'].split('_',1)[1] for x in runs}):
        group=[x for x in runs if x['profile'].endswith('_'+label)]
        need(len(group)==3,label)
        item=dict(profile=label)
        for k in group[0]:
            if k!='profile':item[k]=st.median(float(x[k]) for x in group)
        summary.append(item)
        print(label,'median run peak AXI',item['peak_axi'],'SQ batch',item['max_sq_batch'],'IOPS',item['iops'])
    save(root/'timed_summary.csv',summary)
    need(any(x['peak']>1 for x in rows),'no actual overlapping AW to B observed')
    print('PASS timed DMA',len(rows),'physical reads')
if __name__=='__main__':analyze(Path(sys.argv[1]))
