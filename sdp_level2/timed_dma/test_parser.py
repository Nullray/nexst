import sys,contextlib,io,tempfile
from pathlib import Path
sys.path.insert(0,str(Path('build/timed_dma/kit').resolve()))
import selftest
from check import analyze,matrix
def fixture():
    lines=selftest.fixture(30).split('SDP_CASE_BEGIN')[0].splitlines()
    lines+=['SDP_NOMERGES 2','SDP_REGION '+'e'*64,'HOST_REGION '+'e'*64]
    n=0
    for name,(svc,gap,irq,sleep,_,win,b,p) in matrix('timed'):
        q,batch=[int(x[1:]) for x in name.split('_')[1:3]]
        def boundary():
            lines.extend([f'BOUNDARY t={n*2000000} reads={n} commits={n} irq={n}',f'COUNTERS waits={n} memR={n} memW={n}'])
        lines.extend([f'SDP_CASE_BEGIN {name}',f'CONTROL sleep_us={sleep} defer=0',f'PROFILE {name} service={svc} gap={gap} irq={irq} wait=0'])
        boundary()
        lines.append(f'SDP_BATCH {batch}')
        lines.append(f'ioengine=io_uring, iodepth={q}')
        for cid in range(32):
            lba=cid*8
            t=n*2000000+5
            due=t+svc
            last=due+20+p*127
            cq=last+120
            if cid%batch==0:lines.append(f'SQ_TAIL t={t-1} n={batch} slot={(cid+batch)%64} depth=64')
            lines.extend([f'FREEZE fetch={t} cid={cid} lba={lba} submit={t} t0={t} t1={t} t2={t} h0=1 h1=300 h2=400 physical_ns=20000 sleep_ns={sleep*1000}',
                f'PHYSICAL_READ lba={lba} n=4096 host_ns=15000',
                f'NVME_READ q=1 cid={cid} lba={lba} bytes=4096 fetch={t} due={due}',
                f'WRITER fetch={t} cid={cid} dispatch={due} first_aw={due+10} first_w={due+20} last_w={last} first_b={due+70} last_b={last+60} beats=128 bursts={128//b} peak={win} min_period={p} window={win} burst={b} period={p}',
                f'IO cid={cid} status=0 bytes=4096 fetch={t} due={due} first_ack={due+70} last_ack={last+60} beats=128 cq_ack={cq} irq_due={cq+irq}',
                f'NVME_CQ q=1 cid={cid} status=0 irq_cycle={cq+irq}',
                f'CQ_HEAD t={cq+irq+5} n=1 slot={cid+1} depth=64'])
            n+=1
        lines.extend(['err= 0','  read: IOPS=100,','  cpu  : usr=11.1%, sys=12.2%, ctx=3,',' slat (usec): avg=2',' clat (msec): avg=3',' lat (usec): avg=3002','SDP_NVME_IRQ before=5 after=33',f'SDP_CASE_END {name}'])
        boundary()
    lines.extend(['SDP_REAL_READ_PASS','SDP_LINUX_PASS',f'NVME_DONE reads={n} commits={n} IRQ={n} stalls32=400 result=0','*** PASSED ***'])
    return '\n'.join(lines)
with tempfile.TemporaryDirectory() as tmp,contextlib.redirect_stdout(io.StringIO()):
    d=Path(tmp)
    (d/'memory_stats0.csv').write_text('totalReads,totalWrites,brespError,rrespError\n100,200,0,0\n')
    log=d/'console.log'
    text=fixture()
    log.write_text(text);analyze(d)
    from compare import compare
    import shutil
    boots=[]
    for i in range(3):
        root=d/str(i)
        boots.append(root)
        (root/'recheck').mkdir(parents=True)
        shutil.copy(d/'runs.csv',root/'recheck')
        for f in ('software.sha256','hardware.sha256','exit'):(root/f).write_text('0')
    diffs=io.StringIO()
    compare(boots,diffs)
    assert len(diffs.getvalue().splitlines())>400
    for key,bad in [('SQ_TAIL ','missing '),('CQ_HEAD ','missing '),('peak=16 ','peak=17 '),('min_period=64 ','min_period=1 '),('SDP_REGION e','SDP_REGION f'),('WRITER ','missing '),('t1=5 ','t1=6 ')]:
        assert key in text
        log.write_text(text.replace(key,bad,1))
        try:analyze(d)
        except ValueError:continue
        raise AssertionError(key)
print('PASS 81-case synthetic log and seven injected faults')
