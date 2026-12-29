#!/usr/bin/env python3
"""Exercise actual QEMU exit against fake PCI/XDMA/ST files, never hardware."""
import argparse
import ctypes
import hashlib
import json
import mmap
import os
from pathlib import Path
import socket
import struct
import subprocess
import tempfile
import threading
import time

FPGA, NIC = 'fffe:00:01.0', 'fffe:00:02.3'


def put32(mapping, offset, value):
    ctypes.c_uint32.from_buffer(mapping, offset).value = value


def get32(mapping, offset):
    return struct.unpack_from('<I', mapping, offset)[0]


def qmp(stream, execute, arguments=None):
    stream.write(json.dumps(dict(execute=execute, arguments=arguments or {})).encode() + b'\n')
    while True:
        line = stream.readline()
        assert line, 'QMP closed before reply: ' + execute
        response = json.loads(line)
        assert 'error' not in response, response
        if 'return' in response:
            return response['return']


def run_case(args, transport, mode, initial=0x0142, cycles=1):
    assert not Path('/sys/bus/pci/devices', FPGA).exists()
    assert not Path('/sys/bus/pci/devices', NIC).exists()
    label = f'{transport}-{mode}-{initial:04x}-{cycles}'
    with tempfile.TemporaryDirectory(prefix='scope-exit-model-') as tmp:
        root = Path(tmp)
        (root / FPGA).mkdir()
        (root / FPGA / 'resource').write_text('0 0 0\n0 0 0\n800000000 bffffffff 200\n' + '0 0 0\n' * 3)
        for i in range(4):
            (root / f'fffe:00:02.{i}').mkdir()
        config = bytearray(256)
        struct.pack_into('<HHH', config, 0, 0x8086, 0x150e, initial)
        config[8:12] = bytes([0, 0, 0, 2])
        config_path = root / NIC / 'config'
        config_path.write_bytes(config)
        (root / NIC / 'resource').write_text('10000000 1007ffff 200\n' + '0 0 0\n' * 5)
        (root / NIC / 'resource0').write_bytes(bytes(0x80000))
        (root / 'backends.json').write_text(json.dumps({'version': 1, 'devices': [{'type': 'igb', 'real-host-bdf': NIC}]}))
        for name, size in [('user', 0x2000000), ('ctrl', 0x100010000), ('bypass', 0x400000000)]:
            with (root / name).open('wb') as f:
                f.truncate(size)
        notify_writer = None
        if transport == 'qdma-st':
            os.mkfifo(root / 'notify')
            notify_writer = os.open(root / 'notify', os.O_RDWR | os.O_NONBLOCK)
        with (root / NIC / 'resource0').open('r+b') as f:
            regs = mmap.mmap(f.fileno(), 0x80000)
        stopped = threading.Event()
        reset_count = [0]
        def hardware():
            while not stopped.wait(.0002):
                ctrl = get32(regs, 0)
                if ctrl & 0x04000000:
                    put32(regs, 0, ctrl & ~(0x04000000 | 4))
                    reset_count[0] += 1
        worker = threading.Thread(target=hardware)
        worker.start()
        results = []
        proc = None
        try:
            for cycle in range(cycles):
                logfile = args.output / f'{label}-{cycle}.log'
                free_trace = root / 'free.log'
                free_trace.unlink(missing_ok=True)
                put32(regs, 8, 0)
                device = (f'scope-fpga-vswitch,id=scope,bus=rp,backend-config={root}/backends.json,fpga-host-bdf={FPGA},'
                          f'xdma-user-dev={root}/user,xdma-bypass-dev={root}/bypass,'
                          f'xdma-ctrl-dev={root}/ctrl,'
                          'guest-ddr-base=0x80000000,guest-ddr-size=0x80000000')
                if transport == 'qdma-st':
                    device += f',qdma-c2h-dev={root}/notify'
                env = dict(os.environ, LD_PRELOAD=str(args.shim), LD_LIBRARY_PATH=str(args.package / 'lib'),
                           SCOPE_TEST_SYSFS=tmp, SCOPE_TEST_CTRL=str(root / 'ctrl'),
                           SCOPE_TEST_C2H=str(root / 'notify'), SCOPE_TEST_FREE_TRACE=str(free_trace),
                           SCOPE_TEST_STOP_NIC_CONFIG=str(config_path))
                with logfile.open('w') as output:
                    proc = subprocess.Popen([str(args.qemu), '-L', str(args.package / 'pc-bios'),
                        '-machine', 'q35', '-S', '-m', '128M', '-nodefaults', '-display', 'none',
                        '-monitor', 'none', '-serial', 'none', '-qmp', f'unix:{root}/qmp,server=on,wait=off',
                        '-device', 'pcie-root-port,id=rp', '-device', device],
                        stdout=output, stderr=subprocess.STDOUT, env=env)
                    ready = 'QDMA_ST_READY' if transport == 'qdma-st' else 'DMA32 CFG/BAR RX thread started'
                    deadline = time.monotonic() + 5
                    while ready not in logfile.read_text():
                        assert proc.poll() is None, logfile.read_text()
                        assert time.monotonic() < deadline, logfile.read_text()
                        time.sleep(.005)
                    # Readiness is logged during realize, before QEMU has
                    # necessarily installed its main-loop signal handlers.
                    # A QMP reply establishes that orderly quit is available.
                    sock = socket.socket(socket.AF_UNIX)
                    sock.settimeout(5)
                    sock.connect(str(root / 'qmp'))
                    stream = sock.makefile('rwb', buffering=0)
                    assert 'QMP' in json.loads(stream.readline())
                    qmp(stream, 'qmp_capabilities')
                    qmp(stream, 'query-status')
                    before = struct.unpack_from('<H', config_path.read_bytes(), 4)[0]
                    assert before & 4
                    resets_before_stop = reset_count[0]
                    put32(regs, 0x100, 0x102)
                    put32(regs, 0x400, 0x10a)
                    if mode == 'drain-timeout':
                        put32(regs, 8, 0x80000)
                    if mode in ('qmp-quit', 'unrealize-then-quit'):
                        if mode == 'unrealize-then-quit':
                            qmp(stream, 'qom-set', {'path': '/machine/peripheral/scope', 'property': 'realized', 'value': False})
                        qmp(stream, 'quit')
                    else:
                        proc.terminate()
                    returncode = proc.wait(timeout=6)
                    stream.close()
                    sock.close()
                assert returncode == 0, logfile.read_text()
                text = logfile.read_text()
                after = struct.unpack_from('<H', config_path.read_bytes(), 4)[0]
                assert not get32(regs, 0x100) & 2 and not get32(regs, 0x400) & 2, text
                assert get32(regs, 0) & 4 and reset_count[0] == resets_before_stop, text
                if mode == 'drain-timeout':
                    assert after == before and after & 4, text
                    assert 'DMA drain failed' in text and 'process cleanup failed' in text, text
                    assert '[REAL][RESTORE]' not in text and not free_trace.exists(), text
                else:
                    assert after == initial & ~4 and not after & 4, (hex(after), text)
                    assert text.count('[REAL][RESTORE]') == 1, text
                    assert text.count('[SCOPE IGB][STOP]') == 1, text
                    if mode == 'unrealize-then-quit':
                        assert 'Device exited and cleaned up.' in text and '[EXIT]' not in text, text
                    else:
                        assert text.count('[EXIT] process cleanup complete') == 1, text
                    if transport == 'xdma-dma32':
                        # FREE must observe BME already disabled, not run before drain.
                        assert free_trace.read_text().strip() == f'{after:04x}'
                results.append(dict(cycle=cycle, command_before=f'{before:04x}', command_after=f'{after:04x}',
                                    qemu_returncode=returncode, bme_after=bool(after & 4)))
        finally:
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
            stopped.set()
            worker.join()
            regs.close()
            if notify_writer is not None:
                os.close(notify_writer)
        print('PASS', label, flush=True)
        return dict(case=label, runs=results)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ['qemu', 'package', 'shim', 'output']:
        parser.add_argument('--' + name, required=True, type=lambda value: Path(value).resolve())
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    cases = []
    for transport in ['xdma-dma32']:
        for mode in ['sigterm', 'qmp-quit', 'unrealize-then-quit', 'drain-timeout']:
            cases.append(run_case(args, transport, mode))
        cases.append(run_case(args, transport, 'sigterm', initial=0x0546))
        cases.append(run_case(args, transport, 'qmp-quit', cycles=2))
    result = dict(status='pass', count=len(cases), cases=cases, hardware_operations_executed=False,
                  qemu_sha256=hashlib.sha256(args.qemu.read_bytes()).hexdigest(), board_validation='pending')
    (args.output / 'RESULTS.json').write_text(json.dumps(result, indent=2) + '\n')
    print('QEMU_EXIT_CLEANUP_PASS', len(cases))


if __name__ == '__main__':
    main()
