from pathlib import Path
import random,sys

def profiles(mode):
    if mode!='timed':raise ValueError(mode)
    # q, batch, service, window, burst, period, extra host wait
    cases=set()
    for q,batch in [(1,1),(4,1),(4,4),(16,1),(16,16)]:
        for w,b in [(1,1),(16,1),(16,2)]:
            cases.add((q,batch,30000,w,b,1,0))
        if batch==q and q>1:
            for w in (1,16):cases.add((q,batch,1000000,w,1,1,0))
    for w in (2,4,8):cases.add((1,1,30000,w,1,1,0))
    for period in (4,16,64,256):cases.add((1,1,30000,16,1,period,0))
    cases.add((1,1,30000,16,1,1,1000))
    return {f'q{q}_a{batch}_s{svc}_w{w}_b{b}_p{p}_h{h}':(svc,0,20,h,0,w,b,p)
            for q,batch,svc,w,b,p,h in sorted(cases)}

def matrix(mode):
    rng=random.Random(132)
    p=profiles(mode)
    for block in range(1,4):
        names=list(p)
        rng.shuffle(names)
        for name in names:
            yield f'b{block}_{name}',p[name]

if __name__=='__main__':
    d=Path(sys.argv[1])
    plan=dict(matrix(sys.argv[2]))
    (d/'mode').write_text(sys.argv[2]+'\n')
    (d/'pause_cases.inc').write_text(''.join('{"%s", {%d,%d,%d,%d,%d,%d,%d,%d}},\n'%(name,*args) for name,args in plan.items()))
    s=Path('nvme/remote132/guest.sh').read_text()
    a=s.index('    for name in base')
    b=s.index('      before=$(nvme_irq)',a)
    s=s[:a]+'''    for name in '''+' '.join(plan)+'''; do
      case "$name" in *_q4_*) q=4;; *_q16_*) q=16;; *) q=1;; esac
      bs=4096
      rw=read
      case "$name" in *rand4*) rw=randread;; *seq8*) bs=8192;; esac
      size=$((32*bs))
'''+s[b:]
    s=s.replace('--rw=read','--rw="$rw" --randrepeat=1').replace('--bs=4096','--bs="$bs"').replace('--size=128k --io_size=128k','--size="$size" --io_size="$size"')
    # Keep the IRQ sample in the current shell, without fork, awk or command substitution.
    start=s.index('    nvme_irq()')
    end=s.index('    i=0',start)
    s=s[:start]+"""    nvme_irq() {
      count=0
      while read -r vector hits rest; do
        case "$rest" in *nvme*) count=$((count+hits));; esac
      done </proc/interrupts
    }
"""+s[end:]
    s=s.replace('before=$(nvme_irq)', 'echo "SDP_PRE_IRQ $name"; nvme_irq; before=$count')
    s=s.replace('after=$(nvme_irq)', 'echo "SDP_FIO_EXIT $name"; nvme_irq; after=$count')
    s=s.replace('    for name in ', """    dd if=/dev/nvme0n1 of=/tmp/region bs=4096 count=32
    [ "$(wc -c </tmp/region)" -eq 131072 ]
    echo "SDP_REGION $(sha256sum /tmp/region | cut -d' ' -f1)"
    echo 2 > /sys/block/nvme0n1/queue/nomerges
    echo "SDP_NOMERGES $(cat /sys/block/nvme0n1/queue/nomerges)"
    for name in """)
    s=s.replace('      bs=4096', """      case "$name" in *_a4_*) batch=4;; *_a16_*) batch=16;; *) batch=1;; esac
      bs=4096""")
    s=s.replace('--iodepth="$q"', '--iodepth="$q" --iodepth_batch_submit="$batch"')
    s=s.replace('      fio --eta=never','      echo "SDP_BATCH $batch"\n      fio --eta=never')
    s=s.replace('fio --eta=never','fio --disk_util=0 --eta=never')
    assert '$(nvme_irq)' not in s and 'SDP_FIO_EXIT' in s and '--disk_util=0' in s
    (d/'pause_guest.sh').write_text(s)
    print(len(plan),'cases',len(plan)*32,'reads')
