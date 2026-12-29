"""Verify one physical Linux boot and retain raw per-I/O and per-case measurements."""
import csv
import re
import statistics
import sys
from pathlib import Path

cases=['base','host','service','gap','irq','qd4','qd16','repeat']

def need(ok,msg):
    if not ok: raise ValueError(msg)

def records(text,prefix):
    return [dict((k,int(v)) for k,v in re.findall(r'(\w+)=(\d+)',line))
            for line in text.splitlines() if line.startswith(prefix)]

def save(path,rows):
    with path.open('w') as f:
        w=csv.DictWriter(f,fieldnames=rows[0].keys())
        w.writeheader()
        w.writerows(rows)

def verify(root,lat,*,fixture=False,plan=None):
    names=list(plan) if plan else cases
    log=(root/'console.log').read_text(errors='replace').replace('\r','')
    need(not re.search(r'Kernel panic|Oops:|I/O error|NVME_FAIL|SDP_LINUX_FAIL|PROTOCOL TEST|\[TIMEOUT\]|timed out|\*\*\* FAILED',log),'guest or device failure')
    for tag in ['NM37_PROGRAMMED 210017614868A xcvu37p_0','PHYSICAL_NVME 0000:5e:00.0 /dev/nvme0n1',
                'FireSim fingerprint: 0x46697265','[FASED] maxW=16 maxR=16',
                f'[FASED] writeLatency={lat} readLatency={lat}','Linux version ','SDP_USERSPACE fsnvme',
                'SDP_BOOT_PASS','SDP_TIMER_PASS','SDP_MEMORY_PASS','SDP_NVME_DRIVER nvme /dev/nvme0n1','SDP_REAL_READ_PASS','SDP_LINUX_PASS','*** PASSED ***']:
        need(tag in log,'missing '+tag)
    image=Path(__file__).resolve().with_name('linux.hex')
    size=image.stat().st_size
    need(size%65==0 and size//65*32>0xa000,'invalid Linux image length')
    expected=130+(size//65*32-1)//0x100000
    need(re.findall(r'^\[DDR\] sampled=(\d+) errors=(\d+) before SDP_RUN$',log,re.M)==[(str(expected),'0')],'incomplete DDR check')
    host=re.findall(r'^HOST_FIRST_PAGE ([0-9a-f]{64})$',log,re.M)
    need(len(host)==1 and host==re.findall(r'^SDP_FIRST_PAGE ([0-9a-f]{64})$',log,re.M),'first page mismatch')
    with (root/'memory_stats0.csv').open() as f:stats=list(csv.DictReader(f))
    need(stats and int(stats[-1]['totalReads'])>0 and int(stats[-1]['totalWrites'])>0 and
         all(int(x[k])==0 for x in stats for k in ['rrespError','brespError']),'FASED traffic or errors')
    done=records(log,'NVME_DONE ')
    need(len(done)==1 and done[0]['result']==0 and done[0]['IRQ']>0 and
         done[0]['reads']==done[0]['commits']==len(records(log,'PHYSICAL_READ ')),'controller totals')
    need(re.findall(r'^SDP_CASE_(BEGIN|END) (\w+)$',log,re.M)==[(k,n) for n in names for k in ['BEGIN','END']],'incomplete case sequence')
    summary=[]
    transactions=[]
    for name in names:
        part=log.split('SDP_CASE_BEGIN '+name+'\n')[1].split('SDP_CASE_END '+name+'\n')[0]
        end=log.split('SDP_CASE_END '+name+'\n')[1].split('SDP_CASE_BEGIN')[0]
        begin=records(part,'BOUNDARY ')[0]
        finish=records(end,'BOUNDARY ')[0]
        before=records(part,'COUNTERS ')[0]
        after=records(end,'COUNTERS ')[0]
        svc=31000 if name=='service' else 30000
        gap=8 if name=='gap' else 2
        irq=1020 if name=='irq' else 20
        wait=64 if name=='host' else 0
        depth=16 if '_q16_' in name else 4 if '_q4_' in name else {'qd4':4,'qd16':16}.get(name,1)
        if plan:
            svc,gap,irq,_,_=plan[name]
            wait=0
        need(f'PROFILE {name} service={svc} gap={gap} irq={irq} wait={wait}' in part,name+' parameters')
        errors=re.findall(r'\berr=\s*(\d+)\b',part)
        depths=re.findall(r'\biodepth=(\d+)\b',part)
        need(errors and set(errors)=={'0'} and set(depths)=={str(depth)} and 'ioengine=io_uring' in part,name+' fio failed or wrong QD')
        guest_irq=records(part,'SDP_NVME_IRQ ')
        need(len(guest_irq)==1 and guest_irq[0]['after']>guest_irq[0]['before'],name+' guest NVMe interrupt')
        physical=records(part,'PHYSICAL_READ ')
        cmds=records(part,'NVME_READ q=1 ')
        ios=records(part,'IO ')
        notifications=records(part,'NVME_CQ q=1 ')
        bs=8192 if '_seq8_' in name else 4096
        if '_rand4_' in name:need([p['lba'] for p in physical]!=list(range(0,256,8)),name+' missing randomization')
        need(sorted((p['lba'],p['n']) for p in physical)==[(i*(bs//512),bs) for i in range(32)],name+' region or length')
        need(len(ios)==len(cmds)==len(notifications)==32 and finish['t']>begin['t'] and
             finish['irq']>begin['irq'] and all(finish[k]-begin[k]==32 for k in ['reads','commits']),name+' incomplete I/O')
        latency=[]
        outstanding={}
        for p,c in zip(physical,cmds):
            need(c['lba']==p['lba'] and c['bytes']==p['n'] and c['due']-c['fetch']==svc,name+' read mismatch')
            need((c['fetch'],c['cid']) not in outstanding and p['host_ns']>0,name+' duplicate command or invalid host time')
            outstanding[c['fetch'],c['cid']]=p
        for io,event in zip(ios,notifications):
            p=outstanding.pop((io['fetch'],io['cid']))
            need(io['cid']==event['cid'] and io['status']==event['status']==0 and io['bytes']==bs and
                 io['beats']>=bs//32 and io['due']-io['fetch']==svc and
                 begin['t']<=io['fetch']<=io['due']<=io['first_ack']<io['last_ack']<io['cq_ack']<=io['irq_due']<=event['irq_cycle']<=finish['t']
                 and io['irq_due']-io['cq_ack']==irq,name+' invalid DMA or IRQ timing')
            latency.append(event['irq_cycle']-io['fetch'])
            transactions.append(dict(profile=name,**p,**io,notify=event['irq_cycle']))
        # Controller residency from completed SQE fetch to CQ DMA ACK.
        # This excludes the guest block layer and is not hardware SSD QD.
        active=set()
        peak=0
        for _,delta,cid in sorted((io[k],delta,io['cid']) for io in ios for k,delta in [('fetch',1),('cq_ack',-1)]):
            if delta>0:
                need(cid not in active,name+' overlapping CID')
                active.add(cid)
                peak=max(peak,len(active))
            else:
                need(cid in active,name+' unmatched completion')
                active.remove(cid)
        need(not active and not outstanding and peak<=depth,name+' unexpected controller concurrency')
        summary.append(dict(profile=name,latency=lat,qd=depth,peak_fetch_to_cq=peak,reads=len(ios),service=svc,gap=gap,irq_delay=irq,host_wait=wait,
                            median_fetch_notify=statistics.median(latency),median_host_ns=statistics.median(p['host_ns'] for p in physical),
                            median_dma_span=statistics.median(x['last_ack']-x['first_ack'] for x in ios),
                            guest_irqs=guest_irq[0]['after']-guest_irq[0]['before'],notifications=finish['irq']-begin['irq'],**{k:(after[k]-before[k])%2**32 for k in before}))
    save(root/'io.csv',transactions)
    save(root/'summary.csv',summary)
    if not fixture:print('PASS physical P4510, guest first-page SHA-256,',len(names),'cases,',len(transactions),'checked reads, FASED',lat)
    return summary

if __name__=='__main__':
    verify(Path(sys.argv[1]),int(sys.argv[2]))
