#!/usr/bin/env bash
# Build from a routed baseline or resume a completed post-route candidate.
set -euo pipefail
[[ $# == 3 || ( $# == 4 && $4 == resume ) ]] || { echo "usage: $0 timed|untimed ROUTED.dcp NEW_DIR [resume]" >&2; exit 2; }
[[ $1 == timed || $1 == untimed ]] || exit 2
tools=$(cd "$(dirname "$0")" && pwd)
dcp=$(realpath -e "$2")
mkdir "$3"
cd "$3"
trap 'echo "$?" >exit' EXIT
sha256sum "$dcp" "$tools"/nm37_{bitstream,postroute}.tcl >inputs.sha256
echo "Building $1 from $dcp" >stage
"${VIVADO:-/opt/Xilinx_2020.2/Vivado/2020.2/bin/vivado}" -mode batch -source "$tools/nm37_bitstream.tcl" -tclargs "$dcp" "$PWD/output" "$1" "${@:4}" >build.log 2>&1
sha256sum --quiet -c inputs.sha256
(
    cd output
    probe=system.ltx
    if [[ $1 == untimed ]]; then probe=debug_nets.ltx; fi
    for f in system.bit "$probe" part.txt route.rpt timing.rpt utilization.rpt; do test -s "$f"; done
    sha256sum system.bit "$probe" part.txt *.rpt >SHA256SUMS
    sha256sum --quiet -c SHA256SUMS
)
echo done >stage
