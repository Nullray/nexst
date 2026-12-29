#!/bin/bash
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
src=$(realpath -e "$1")
mkdir "$2"
cd "$2"
job=$PWD
trap 'echo "$?" > "$job/exit"' EXIT
echo "$$" >pid
sha256sum "$src" "$tools"/nm37_{nociv,postroute}.tcl >inputs.sha256
grep -q '^c7cec91989d437250599620696450d29e0b828142827671163891f89d73bf70f ' inputs.sha256
echo migration >stage
"${VIVADO:-/opt/Xilinx_2020.2/Vivado/2020.2/bin/vivado}" -mode batch -source "$tools/nm37_nociv.tcl" -tclargs "$src" "$PWD/output" >build.log 2>&1
sha256sum --quiet -c inputs.sha256
cd output
test -s debug_nets.ltx
python3 - <<'PY'
from pathlib import Path
p=Path('system.bit')
with p.open('rb') as f: h=f.read(4096)
if p.stat().st_size < 1000000 or b'xcvu37p-fsvh2892-2L-e\0' not in h or bytes.fromhex('3001800104b79093') not in h:
    raise SystemExit('unexpected bitstream part or IDCODE')
PY
sha256sum system.bit debug_nets.ltx after.route after.rpt after.drc after.cdc skew.rpt utilization.rpt >SHA256SUMS
cd ..
echo done >stage
