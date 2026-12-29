#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
mkdir -p logs
exec 9>logs/build.lock
flock -n 9 || exit 2
exec >>logs/build.log 2>&1
echo $$ >logs/pid
trap 'rc=$?; echo "$(date -Is) EXIT $rc"; echo "$rc" >"$root/logs/exit_code"' EXIT
cd work_farm
export LC_ALL=C
board=nm37_vu37p
role=target_nanhu-g_proto_nm37_vu37p
shell=shell_nm37_vu37p_nm37_vu37p
stage(){
 local name=$1 act=$2 prj=$3 dest=$4 log="$root/logs/$1-$2.log"
 echo "$(date -Is) BEGIN $name $act"
 mkdir -p "hw_plat/$name" fpga/vivado_prj
 (cd fpga/vivado_prj && /opt/Xilinx_2020.2/Vivado/2020.2/bin/vivado -nojournal -nolog -mode batch -source "$root/work_farm/fpga/scripts/mk.tcl" -notrace -tclargs "$act" "" "$root/work_farm/hw_plat/$name" "$board" "$prj") >"$log" 2>&1 || { tail -35 "$log"; return 1; }
 if grep -q '^ERROR:' "$log" || ! test -s "$dest"; then tail -30 "$log"; return 1; fi
 echo "$(date -Is) OK $name $act"
}
synth(){
 stage "$1" prj_gen "$2" "hw_plat/$1/system.hdf" && stage "$1" run_syn "$2" "fpga/vivado_out/$1/dcp/synth.dcp"
}
synth "$shell" "shell nm37_vu37p" & s=$!
synth "$role" "target nanhu-g proto" & r=$!
rc=0; wait "$s" || rc=1; wait "$r" || rc=1; test "$rc" = 0
stage "$role" bit_gen "target nanhu-g proto" "hw_plat/$role/system.bit"
cd "hw_plat/$role"
test -s debug_nets.ltx
sha256sum system.bit system.hdf debug_nets.ltx > SHA256SUMS
sha256sum -c SHA256SUMS
cd "$root"
