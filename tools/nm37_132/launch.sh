#!/bin/bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
mode=${1:-timed}
case "$mode" in timed|untimed) ;; *) echo 'expected timed or untimed'; exit 2;; esac
cd "$mode"
root=$PWD
if [[ ! -s READY ]]; then echo "Waiting for verified $mode non-CIV bitstream"; exit 3; fi
sha256sum --quiet -c READY
sha256sum --quiet -c hardware.sha256 software.sha256 runtime.sha256
python3 -I -c 'import sys; sys.path.insert(0,sys.argv[1]); import control;control.bit_check(control.HERE/"system.bit");control.inspect()' "$root"
if [[ $mode == timed ]];then python3 -I control.py inspect; fi
if [[ ${2:-inspect} == inspect ]];then echo "READY $mode"; exit; fi
[[ $2 == run && $# == 2 ]] || exit 2
exec 9>"$HOME/.sdp-nm37-132.lock"
flock -n 9 || { echo 'NM37 busy'; exit 1; }
sudo -v
boots=1
if [[ $mode == timed ]];then boots=3; fi
for ((boot=1;boot<=boots;boot++));do
(
    out="$root/results/$(date -u +%Y%m%dT%H%M%SZ)-$$"
    mkdir -p "$out"
    cd "$out"
    exec > >(tee run.log) 2>&1
    trap 'rc=$?; echo "$rc" >exit; echo "exit=$rc $out/run.log"' EXIT
    cp "$root"/{hardware.sha256,software.sha256,runtime.sha256,timing.txt,mode} .
    echo "Boot $boot/$boots $mode"
    if [[ $mode == timed ]];then
        sudo /usr/bin/python3 -I -u "$root/slot1.py" 30 2>&1 | tee console.log
        python3 -I "$root/check.py" "$out"
    else
        sudo /usr/bin/python3 -I -u "$root/slot1.py" native 2>&1 | tee console.log
        grep -Fx SDP_LINUX_PASS console.log
    fi
)
done
