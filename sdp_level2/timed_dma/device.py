"""Only Identify and NVM Read reach the physical controller. Linux x86_64."""
import ctypes as C
import hashlib
import fcntl, os, re, stat, struct, sys, socket, subprocess, time
from pathlib import Path

class Cmd(C.Structure):
    _fields_=[('opcode',C.c_uint8),('flags',C.c_uint8),('reserved',C.c_uint16),
              ('nsid',C.c_uint32),('cdw2',C.c_uint32),('cdw3',C.c_uint32),
              ('metadata',C.c_uint64),('addr',C.c_uint64),('metadata_len',C.c_uint32),
              ('data_len',C.c_uint32)]+[(f'cdw{i}',C.c_uint32) for i in range(10,16)]+[
              ('timeout',C.c_uint32),('result',C.c_uint32)]
assert C.sizeof(Cmd)==72 and Cmd.cdw10.offset==40

def check(ok,msg):
    if not ok: raise ValueError(msg)

def locate(name):
    check(re.fullmatch(r'/dev/nvme[0-9]+n[1-9][0-9]*',name),'需要整块 NVMe 命名空间，不接受文件或分区')
    node=Path('/sys/class/block')/Path(name).name
    check(node.exists(),'未找到 NVMe 命名空间，检查 PCIe 枚举与宿主 nvme 驱动')
    pci=next((p for p in node.resolve().parents if (p/'class').is_file() and
              (p/'class').read_text().strip()=='0x010802'),None)
    check(pci is not None and (pci/'driver').resolve().name=='nvme','要求本地 PCIe NVMe')
    return node,pci

class Physical:
    def __init__(self,name):
        node,pci=locate(name)
        self.fd=os.open(name,os.O_RDONLY|os.O_EXCL|os.O_NOFOLLOW|os.O_CLOEXEC)
        try:
            st=os.fstat(self.fd)
            check(stat.S_ISBLK(st.st_mode) and node.resolve()==Path(
                f'/sys/dev/block/{os.major(st.st_rdev)}:{os.minor(st.st_rdev)}').resolve(),'设备发生变化')
            self.nsid=fcntl.ioctl(self.fd,0x4e40)
            check(self.nsid>0,'invalid nsid')
            self.ctrl=self.command(True,0,4096,1,0,0)
            self.ns=self.command(True,self.nsid,4096,0,0,0)
            self.ids=struct.pack('<HH',*[int((pci/k).read_text(),16) for k in ('vendor','device')])
            self.blocks=int.from_bytes(self.ns[:8],'little')
            fmt=self.ns[26]&15
            md,shift=struct.unpack_from('<HB',self.ns,128+4*fmt)
            check(self.ns[26]&0x70==0 and md==0 and shift in (9,12) and self.blocks>0,'仅支持 512/4096 B 无元数据 LBA')
            self.bs=1<<shift
            check(self.blocks*self.bs==int((node/'size').read_text())*512,'namespace size mismatch')
            print('PHYSICAL_NVME',pci.name,name,'nsid',self.nsid,'LBA',self.bs,'model',self.ctrl[24:64].decode(errors='replace').strip(),flush=True)
        except BaseException:
            os.close(self.fd)
            raise
    def command(self,admin,nsid,n,lo,hi,nlb):
        buf=C.create_string_buffer(n)
        cmd=Cmd(opcode=6 if admin else 2,nsid=nsid,addr=C.addressof(buf),data_len=n,
                cdw10=lo,cdw11=hi,cdw12=nlb,timeout=10000)
        rc=fcntl.ioctl(self.fd,0xc0484e41 if admin else 0xc0484e43,cmd,True)
        check(rc==0,f'NVMe status {rc:#x}')
        return buf.raw
    def read(self,lba,n):
        check(0<n<=8192 and n%self.bs==0 and lba>=0 and lba+n//self.bs<=self.blocks,'invalid read')
        return self.command(False,self.nsid,n,lba&0xffffffff,lba>>32,n//self.bs-1)
    def serve(self,s):
        s.sendall(self.ids+self.ctrl+self.ns)
        while True:
            request=s.recv(12)
            if not request:return
            while len(request)<12:
                chunk=s.recv(12-len(request))
                check(chunk,"truncated NVMe request")
                request+=chunk
            lba,n=struct.unpack('<QI',request)
            start=time.monotonic_ns()
            data=self.read(lba,n)
            s.sendall(struct.pack('<Q',time.monotonic_ns()-start)+data)

def run(name,pci=None):
    if pci is None:
        import importlib.util
        spec=importlib.util.spec_from_file_location('pci',Path(__file__).resolve().parents[1]/'nm37/pci.py')
        pci=importlib.util.module_from_spec(spec)
        spec.loader.exec_module(pci)
    original=pci.launch
    def launch(cmd,bar,uid,gid,phase,limit):
        if limit!=180:return original(cmd,bar,uid,gid,phase,limit)
        host,client=socket.socketpair()
        with host,client,subprocess.Popen(cmd+[f'+nvme-fd={client.fileno()}'],pass_fds=(bar,client.fileno()),
                    user=uid,group=gid,extra_groups=[]) as child:
            client.close()
            try:
                host.settimeout(3600)
                disk.serve(host)
                rc=child.wait(timeout=30)
                check(rc==0,f'FireSim exit {rc}')
            finally:
                if child.poll() is None: child.kill()
    disk=Physical(name)
    try:
        print("HOST_FIRST_PAGE",hashlib.sha256(disk.read(0,4096)).hexdigest(),flush=True)
        print("HOST_REGION",hashlib.sha256(b"".join(disk.read(i*8,4096) for i in range(32))).hexdigest(),flush=True)
        pci.launch=launch
        sys.argv[1:3]=['run']
        pci.main()
    finally:
        pci.launch=original
        os.close(disk.fd)

if __name__=='__main__':
    try:
        if sys.argv[1]=='run':run(sys.argv[2])
        elif sys.argv[1]=='probe':
            drive=Physical(sys.argv[2])
            try:check(len(drive.read(0,4096))==4096,'short read')
            finally:os.close(drive.fd)
            print('PASS Identify + 4 KiB physical read')
        else:locate(sys.argv[1])
    except (OSError,ValueError) as e:sys.exit(str(e))
