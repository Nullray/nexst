#!/usr/bin/env python3
"""Inspect the NM37 BAR2 bridge window; --repair restores a disabled window.

Only the immediate upstream bridge's prefetchable window is written. XiangShan
must already be held in reset and the unbound B650 must have bus mastering off.
No reset, DDR load, PCI rescan, BAR reassignment, or USB data operation is done.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
PCI = Path('/sys/bus/pci/devices')
FPGA_BDF = '0000:2a:00.0'
USB_BDF = '0000:c2:00.0'
REGISTERS = {'base_lo': (0x24, 2), 'limit_lo': (0x26, 2),
             'base_hi': (0x28, 4), 'limit_hi': (0x2c, 4)}


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def config_read(device, offset, width):
    with (device / 'config').open('rb', buffering=0) as handle:
        handle.seek(offset)
        data = handle.read(width)
    require(len(data) == width, f'Short PCI config read: {device.name}/{offset:#x}')
    return int.from_bytes(data, 'little')


def config_write(device, name, value):
    offset, width = REGISTERS[name]
    with (device / 'config').open('r+b', buffering=0) as handle:
        handle.seek(offset)
        require(handle.write(value.to_bytes(width, 'little')) == width,
                f'Short PCI config write: {device.name}/{name}')


def decode_window(registers):
    require(registers['base_lo'] & 15 == 1 and registers['limit_lo'] & 15 == 1,
            'Expected a 64-bit prefetchable bridge window.')
    base = (registers['base_hi'] << 32) | ((registers['base_lo'] & 0xfff0) << 16)
    limit = ((registers['limit_hi'] << 32) |
             ((registers['limit_lo'] & 0xfff0) << 16) | 0xfffff)
    return base, limit


def encode_window(base, limit):
    require(0x100000000 <= base <= limit < 1 << 64,
            'Repair requires a BAR2 range above 4 GiB.')
    require(base & 0xfffff == 0 and (limit + 1) & 0xfffff == 0,
            'BAR2 bounds must be aligned to the bridge 1 MiB granularity.')
    return {'base_lo': ((base >> 16) & 0xfff0) | 1,
            'limit_lo': ((limit >> 16) & 0xfff0) | 1,
            'base_hi': base >> 32, 'limit_hi': limit >> 32}


def write_checked(name, value, read, write):
    write(name, value)
    require(read()[name] == value, 'Bridge register readback failed: ' + name)


def restore_disabled_window(original, read, write):
    # Disable the high window first. Restore low fields before lowering base_hi
    # so that restoration cannot temporarily open an unintended low window.
    for name, value in [('limit_hi', 0), ('base_lo', original['base_lo']),
                        ('limit_lo', original['limit_lo']),
                        ('base_hi', original['base_hi']),
                        ('limit_hi', original['limit_hi'])]:
        write_checked(name, value, read, write)
    require(read() == original, 'Original disabled window was not restored.')


def program_window(original, desired, read, write):
    require(decode_window(original)[0] > decode_window(original)[1],
            'Current window is enabled; this tool only repairs disabled windows.')
    decode_window(desired)
    require(desired['base_hi'] > 0 and decode_window(desired)[0] <= decode_window(desired)[1],
            'Desired window must be enabled and above 4 GiB.')
    require(read() == original, 'Bridge state changed; no writes performed.')
    try:
        # Keep the window disabled until the final limit_hi write.
        for name, value in [('limit_hi', 0), ('base_hi', desired['base_hi']),
                            ('base_lo', desired['base_lo']),
                            ('limit_lo', desired['limit_lo']),
                            ('limit_hi', desired['limit_hi'])]:
            write_checked(name, value, read, write)
        require(read() == desired, 'Final bridge window verification failed.')
    except Exception as error:
        try:
            restore_disabled_window(original, read, write)
        except Exception as rollback:
            raise RuntimeError(f'Repair failed: {error}; rollback also failed: {rollback}') from error
        raise RuntimeError(f'Repair failed: {error}; original disabled window restored.') from error


def driver(device):
    link = device / 'driver'
    return link.resolve(strict=True).name if link.is_symlink() else None


def inspect():
    fpga, usb = PCI / FPGA_BDF, PCI / USB_BDF
    for device, vendor, identity in [(fpga, '0x10ee', '0x903f'), (usb, '0x1022', '0x43fd')]:
        require((device / 'vendor').read_text().strip() == vendor and
                (device / 'device').read_text().strip() == identity,
                'Unexpected PCI identity: ' + device.name)
    bridge = fpga.resolve(strict=True).parent
    require((bridge / 'class').is_file() and
            int((bridge / 'class').read_text().strip(), 16) >> 8 == 0x0604,
            'FPGA parent is not a PCI bridge.')
    children = sorted(p.name for p in bridge.iterdir() if (p / 'class').is_file())
    require(children == [FPGA_BDF], 'Bridge has other downstream devices: ' + str(children))
    resources = [[int(v, 16) for v in line.split()] for line in (fpga / 'resource').read_text().splitlines()]
    base, limit, flags = resources[2]
    require(base and limit >= base and flags & 0x200 and flags & 0x2000,
            'BAR2 is not assigned prefetchable memory.')
    lo, hi = config_read(fpga, 0x18, 4), config_read(fpga, 0x1c, 4)
    require(lo & 15 == 12 and ((hi << 32) | (lo & 0xfffffff0)) == base,
            'Actual FPGA BAR2 differs from kernel resource assignment; rescan diagnosis is required.')
    desired = encode_window(base, limit)
    cached = [[int(v, 16) for v in line.split()] for line in (bridge / 'resource').read_text().splitlines()]
    require(any(a == base and b == limit and f & 0x2000 for a, b, f in cached),
            'Kernel bridge resource differs from BAR2; do not invent a new allocation.')
    require(driver(fpga) == 'xdma', 'FPGA is not bound to XDMA.')
    for name in ('user', 'control', 'bypass'):
        node = Path(f'/sys/class/xdma/xdma0_{name}')
        require(node.exists() and fpga.resolve() in node.resolve().parents,
                'xdma0 does not belong to the selected FPGA.')
    registers = {n: config_read(bridge, *spec) for n, spec in REGISTERS.items()}
    decode_window(registers)
    return {'fpga': FPGA_BDF, 'bridge': bridge.name, 'usb': USB_BDF,
            'bar2_base': base, 'bar2_limit': limit, 'bar2_flags': flags,
            'fpga_command': config_read(fpga, 4, 2),
            'bridge_command': config_read(bridge, 4, 2),
            'usb_command': config_read(usb, 4, 2), 'usb_driver': driver(usb),
            'registers': registers, 'desired': desired}


def reset_read():
    result = subprocess.run([str(ROOT / 'tools/proto/pcie-util'), '/dev/xdma0_user',
                             'read', '0x100000'], text=True, capture_output=True, timeout=10)
    require(result.returncode == 0 and result.stdout.strip() == '00000001',
            'SoC reset must already read 00000001; this tool does not change reset.')
    return result.stdout.strip()


def repair(state):
    require(os.geteuid() == 0, '--repair requires sudo.')
    require(state['fpga_command'] & 2 and state['bridge_command'] & 2,
            'FPGA/bridge MEMORY decoding is disabled; stop for separate diagnosis.')
    require(state['usb_driver'] is None and not state['usb_command'] & 4,
            'Repair requires B650 unbound with bus mastering off; complete USB shutdown first.')
    reset = reset_read()
    require(inspect() == state, 'PCI state changed since inspection; no writes performed.')
    stamp = datetime.now(timezone.utc).strftime('%Y%m%d-%H%M%S-%f')
    log = ROOT / 'build/nanhu-host' / f'usb-bar2-bridge-{stamp}.json'
    log.parent.mkdir(parents=True, exist_ok=True)
    record = {'before': state, 'soc_reset': reset, 'status': 'prepared'}
    log.write_text(json.dumps(record, indent=2) + '\n')
    print('Saved:', log, flush=True)
    bridge = PCI / state['bridge']
    def read():
        return {n: config_read(bridge, *spec) for n, spec in REGISTERS.items()}
    def write(name, value):
        print(f'WRITE: {state["bridge"]} {name}={value:08x}', flush=True)
        config_write(bridge, name, value)
    try:
        program_window(state['registers'], state['desired'], read, write)
    except Exception as error:
        record.update(status='failed', error=str(error))
        log.write_text(json.dumps(record, indent=2) + '\n')
        raise
    # Record post-state. A concurrent hotplug/config change requires diagnosis,
    # rather than more writes to a device whose identity may have changed.
    record.update(status='window_restored', after=read())
    log.write_text(json.dumps(record, indent=2) + '\n')
    expected = dict(state, registers=state['desired'])
    require(inspect() == expected, 'PCI state changed after repair; retain reset and inspect the saved record.')
    reset_read()
    record['status'] = 'verified'
    log.write_text(json.dumps(record, indent=2) + '\n')
    print('PASS: actual bridge window now covers BAR2; SoC remains in reset.', flush=True)
    print('Reload and verify the payload using Runbook step 5; previous posted writes may have been lost.', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repair', action='store_true')
    args = parser.parse_args()
    try:
        state = inspect()
        base, limit = decode_window(state['registers'])
        print(f'FPGA {state["fpga"]} BAR2={state["bar2_base"]:#x}..{state["bar2_limit"]:#x}')
        print(f'Bridge {state["bridge"]} actual window={base:#x}..{limit:#x}')
        print('Actual registers:', ' '.join(f'{n}={v:08x}' for n, v in state['registers'].items()))
        print(f'B650 driver={state["usb_driver"] or "unbound"} COMMAND={state["usb_command"]:#06x}')
        if base <= state['bar2_base'] and limit >= state['bar2_limit'] and state['bridge_command'] & 2:
            print('PASS: actual bridge window covers BAR2; no writes.')
        elif base <= limit:
            raise RuntimeError('Window is enabled but does not forward BAR2; manual allocation diagnosis is required.')
        elif args.repair:
            repair(state)
        else:
            print('FAIL: actual bridge window is disabled. No changes.')
            print('With SoC reset=1 and B650 unbound/DMA off, sudo --repair restores the assigned BAR2 window.')
            return 1
        return 0
    except (OSError, RuntimeError, subprocess.SubprocessError, ValueError) as error:
        print('STOP:', error, flush=True)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
