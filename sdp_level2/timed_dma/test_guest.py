from pathlib import Path
import tempfile,subprocess
from plan import matrix
s=Path('build/timed_dma/kit/pause_guest.sh').read_text()
irq=s[s.index('    nvme_irq()'):s.index('    i=0')]
loop=s[s.index('    for name in '):s.index('    cat /proc/interrupts',s.index('    for name in '))]
with tempfile.TemporaryDirectory() as d:
    guest='''set -eu
counter=8
update() { echo "2: $counter SiFive PLIC 2 Edge nvme0q0, nvme0q1" >irq; echo "5: 3045 RISC-V INTC 5 Edge riscv-timer" >>irq; }
update
fio(){
  echo "$*"
  counter=$((counter+32))
  update
}
'''+irq.replace('/proc/interrupts','irq')+loop
    out=subprocess.check_output(['busybox','sh','-c',guest],cwd=d,text=True).splitlines()
    for name,_ in matrix('timed'):
        q,batch=[int(x[1:]) for x in name.split('_')[1:3]]
        i=out.index('SDP_CASE_BEGIN '+name)
        assert out[i+1]=='SDP_BATCH '+str(batch)
        args=out[i+2].split()
        assert all(flag in args for flag in ('--readonly','--rw=read','--direct=1','--bs=4096','--ioengine=io_uring',f'--iodepth={q}',f'--iodepth_batch_submit={batch}','--io_size=131072'))
        assert out[i+5]=='SDP_CASE_END '+name
    for fault in ['exit 3','counter=$counter']:
        r=subprocess.run(['busybox','sh','-c',guest.replace('counter=$((counter+32))',fault)],cwd=d,capture_output=True,text=True)
        assert r.returncode and 'SDP_CASE_END' not in r.stdout
print('PASS 81 BusyBox cases and failure paths')
