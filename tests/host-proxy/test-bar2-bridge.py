#!/usr/bin/env python3
"""Check PCI bridge decoding, programming order and rollback without hardware."""
import importlib.util
import io
from pathlib import Path
from contextlib import redirect_stdout
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('bridge_repair', ROOT / 'tools/repair_usb_bar2_bridge.py')
bridge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)

DISABLED = {'base_lo': 0xfff1, 'limit_lo': 1, 'base_hi': 0, 'limit_hi': 0}
DESIRED = {'base_lo': 1, 'limit_lo': 0xfff1, 'base_hi': 0x2080, 'limit_hi': 0x2083}


class BridgeChecks(unittest.TestCase):
    def mock_config(self, fail_at=None, fail_after_write=False):
        state, history = dict(DISABLED), []
        def read():
            return dict(state)
        def write(name, value):
            history.append((name, value))
            if len(history) == fail_at and not fail_after_write:
                raise OSError('injected config failure')
            state[name] = value
            if len(history) == fail_at:
                raise OSError('injected partial write failure')
        return state, history, read, write

    def test_live_disabled_window_decodes_base_above_limit(self):
        self.assertEqual(bridge.decode_window(DISABLED), (0xfff00000, 0xfffff))

    def test_bar2_round_trip_and_new_allocation(self):
        self.assertEqual(bridge.encode_window(0x208000000000, 0x2083ffffffff), DESIRED)
        for base, limit in [(0x208000000000, 0x2083ffffffff), (0x100200000, 0x1002fffff)]:
            self.assertEqual(bridge.decode_window(bridge.encode_window(base, limit)), (base, limit))

    def test_reject_invalid_granularity_low_or_non_64bit_window(self):
        for base, limit in [(0x80000000, 0xffffffff), (0x100000001, 0x1001fffff),
                            (0x100000000, 0x100200000), (0x200000000, 0x1ffffffff)]:
            with self.assertRaises(RuntimeError):
                bridge.encode_window(base, limit)
        with self.assertRaises(RuntimeError):
            bridge.decode_window(dict(DISABLED, base_lo=0xfff0))

    def test_window_remains_disabled_until_final_write(self):
        state, history, read, write = self.mock_config()
        def guarded_write(name, value):
            write(name, value)
            base, limit = bridge.decode_window(read())
            if len(history) < 5:
                self.assertGreater(base, limit)
        bridge.program_window(DISABLED, DESIRED, read, guarded_write)
        self.assertEqual(state, DESIRED)
        self.assertEqual([n for n, _ in history], ['limit_hi', 'base_hi', 'base_lo', 'limit_lo', 'limit_hi'])

    def test_changed_or_enabled_prestate_performs_no_writes(self):
        state, history, read, write = self.mock_config()
        state['base_lo'] = 0xeee1
        with self.assertRaisesRegex(RuntimeError, 'changed'):
            bridge.program_window(DISABLED, DESIRED, read, write)
        self.assertEqual(history, [])
        with self.assertRaisesRegex(RuntimeError, 'enabled'):
            bridge.program_window(DESIRED, DESIRED, read, write)
        self.assertEqual(history, [])

    def test_failure_at_each_write_restores_original_disabled_window(self):
        for fail_at in range(1, 6):
            for partial in (False, True):
                with self.subTest(fail_at=fail_at, partial=partial):
                    state, history, read, write = self.mock_config(fail_at, partial)
                    def checked_write(name, value):
                        write(name, value)
                        # A successful final programming write may briefly
                        # enable the desired range before a simulated failure.
                        if len(history) > fail_at:
                            base, limit = bridge.decode_window(read())
                            self.assertGreater(base, limit)
                    with self.assertRaisesRegex(RuntimeError, 'original disabled window restored'):
                        bridge.program_window(DISABLED, DESIRED, read, checked_write)
                    self.assertEqual(state, DISABLED)

    def test_register_readback_failure_rolls_back(self):
        state, history, read, write = self.mock_config()
        def dropped_write(name, value):
            if len(history) == 1:
                history.append((name, value))
            else:
                write(name, value)
        with self.assertRaisesRegex(RuntimeError, 'readback failed'):
            bridge.program_window(DISABLED, DESIRED, read, dropped_write)
        self.assertEqual(state, DISABLED)

    def test_persistent_write_failure_reports_rollback_failure(self):
        def broken_write(name, value):
            raise OSError('device disappeared')
        with self.assertRaisesRegex(RuntimeError, 'rollback also failed'):
            bridge.program_window(DISABLED, DESIRED, lambda: dict(DISABLED), broken_write)

    def test_already_correct_window_never_enters_repair(self):
        state = {'fpga': bridge.FPGA_BDF, 'bridge': '0000:29:01.0',
                 'bar2_base': 0x208000000000, 'bar2_limit': 0x2083ffffffff,
                 'bridge_command': 2, 'usb_driver': None, 'usb_command': 0x402,
                 'registers': DESIRED}
        with patch.object(bridge, 'inspect', return_value=state), \
             patch.object(bridge, 'repair') as repair, \
             patch('sys.argv', ['repair_usb_bar2_bridge.py', '--repair']), \
             redirect_stdout(io.StringIO()):
            self.assertEqual(bridge.main(), 0)
            repair.assert_not_called()

    def test_active_usb_dma_prevents_even_reset_read(self):
        state = {'fpga_command': 2, 'bridge_command': 2,
                 'usb_driver': None, 'usb_command': 0x406}
        with patch.object(bridge.os, 'geteuid', return_value=0), \
             patch.object(bridge, 'reset_read') as reset, \
             patch.object(bridge, 'config_write') as write:
            with self.assertRaisesRegex(RuntimeError, 'bus mastering off'):
                bridge.repair(state)
            reset.assert_not_called()
            write.assert_not_called()


if __name__ == '__main__':
    unittest.main()
