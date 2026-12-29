"""Slot 1 production VU37P. Run only from its branch-specific release directory."""
import fcntl
import os
from pathlib import Path
import signal
import struct
import subprocess as sp
import sys
import time

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here))
import control as c

idle_original = c.idle

def idle():
    drv = idle_original()
    if drv == 'xdma':
        c.check(Path('/sys/module/xdma/srcversion').read_text().strip() ==
                '6C44FB8D2A7840D82EA0143', 'Unexpected XDMA version')
        node, = [p for p in Path('/sys/class/xdma').glob('*_control')
                 if c.DEV.resolve() in p.resolve().parents]
        # ABI 5 SR_STATUS, generation zero succeeds only for an empty session.
        buf = bytearray(struct.pack('=IIIIQIIII', 5,0,0,0,0,0,0,0,0))
        with open('/dev/'+node.name, 'r+b', buffering=0) as f:
            fcntl.ioctl(f, 0xc0287832, buf, True)
        version, caps, size, state, generation, maps, *_ = struct.unpack('=IIIIQIIII',buf)
        c.check(version == 5 and not (state or maps), 'XDMA not empty')
    files = [p for p in ['/dev/ttyUL0','/dev/xdma0_peer'] if Path(p).exists()]
    if files:
        r = sp.run(['/usr/bin/fuser','-v',*files], capture_output=True)
        c.check(r.returncode == 1 and not (r.stdout or r.stderr), 'UART or peer busy')
    return drv

c.idle = idle

def native():
    import native as n
    c.check(os.geteuid()==0 and int(os.environ.get('SUDO_UID','0'))>0,'use sudo')
    c.check(not Path('/sys/module/nm37dma').exists(), 'nm37dma already loaded')
    c.check((c.DEV/'driver_override').read_text().strip() in ('','(null)'), 'driver override set')
    c.bit_check(here/'system.bit')
    c.inspect()
    c.jtag('probe')
    power=c.BRIDGE/'power/control'
    old=power.read_text().strip()
    c.check(old in ('on','auto'),'unexpected power policy')
    before=idle()
    try:
        power.write_text('on\n')
        time.sleep(.2)
        c.check((c.BRIDGE/'power/runtime_status').read_text().strip()=='active','bridge offline')
        c.check(idle()==before,'driver changed')
        if before=='xdma':
            (c.DEV/'driver/unbind').write_text(c.BDF+'\n')
        try:
            c.check(c.inspect()=='none','still bound')
            (c.DEV/'remove').write_text('1\n')
            c.jtag('program')
            time.sleep(3)
            c.restore('none')
            sp.run(['insmod',here/'xdma/nm37dma.ko'],check=True)
            try:
                c.check((c.DEV/'driver').resolve().name=='nm37dma','wrong driver')
                n.fpga=c.BDF
                n.build=here
                n.source=here
                n.qemu=here/'qemu-system-x86_64'
                Path('linux.bin').symlink_to(here/'linux.bin')
                n.launch(n.nodes(),'native','',None)
            finally:
                sp.run(['rmmod','nm37dma'],check=True)
        finally:
            c.restore(before)
    finally:
        power.write_text(old+'\n')

if __name__=='__main__':
    signal.signal(signal.SIGTERM,signal.default_int_handler)
    if sys.argv[1:] == ['native']:
        with open('/run/lock/sdp-nm37-slot1.lock','a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
            native()
    elif sys.argv[1:] == ['30']:
        c.main()
    else:
        raise SystemExit('expected native or 30')
