#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
t=tests/nm37-sync
mkdir -p logs
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
iv=()
if ! command -v iverilog >/dev/null; then
    sim=${IVERILOG_ROOT:-$HOME/nexst_kunminghu_scope/build/source-audit/sim-tools/iverilog/usr}
    export PATH="$sim/bin:$PATH"
    iv=(-B "$sim/lib/x86_64-linux-gnu/ivl")
fi
iverilog "${iv[@]}" -g2012 -s tb_scope_proxy -o "$tmp/sim" shell/nm37_vu37p/fpga/sources/hdl/recorder/virtual_pcie_switch_proxy.v "$t/tb_scope_proxy.sv"
for i in {0..6}; do
    vvp "$tmp/sim" "+CASE=$i" | grep "PROXY_PASS case=$i "
done
cc -shared -fPIC -Wall -Wextra -Werror -Iqemu-mount -Iqemu-mount/include "$t/fake-xdma.c" -ldl -o "$tmp/shim.so"
[[ ${1:-} != --rtl ]] || exit 0
bin=qemu-mount/build-nanhu-host/qemu-system-x86_64
python3 "$t/test_scope_exit_cleanup.py" --qemu "$bin" --package qemu-mount --shim "$tmp/shim.so" --output logs/exit-model
python3 "$t/test-physical-xhci.py" "$bin" "$tmp/shim.so"
